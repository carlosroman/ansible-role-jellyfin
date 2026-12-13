# AGENTS.md — Ansible Role

## What this is

An Ansible role for installing the Jellyfin media server. Standard role layout: `tasks/`, `handlers/`, `defaults/`, `vars/`, `templates/`, `files/`, `meta/`.

The role's Galaxy namespace and name are defined in `meta/main.yml`. The fully-qualified role name (e.g., `<namespace>.<role_name>`) is what you reference in playbooks and `molecule/default/converge.yml`.

## Dev commands

All driven by `make`:

| Command | What it does |
|---|---|
| `make lint` | Runs `yamllint .` |
| `make test` | Runs `molecule test` (single distro, defaults to `ubuntu2404`) |
| `make test/ubuntu-2404` | Test against a specific distro |
| `make test/hardware` | Test the hardware acceleration opt-in (`converge-hardware.yml`) |
| `make test/hardware/ubuntu-2604` | That opt-in scenario against Ubuntu 26.04 |
| `make test/bind` | Test the bind addresses opt-in (`converge-bind.yml`) |
| `make test/bind/ubuntu-2604` | That opt-in scenario against Ubuntu 26.04 |
| `make test/pinned` | Test the pinned-release path (`converge-pinned.yml`) |
| `make test/pinned/ubuntu-2604` | That scenario against Ubuntu 26.04 |
| `make test/all` | Test against all 7 supported distros sequentially |

Available distro targets: `ubuntu-2604`, `ubuntu-2404`, `ubuntu-2204`, `debian-13`, `debian-12`, `fedora-44`, `rocky-10`.

Override distro without a make target: `MOLECULE_DISTRO=debian12 molecule test`.

## Molecule setup

- **Driver**: Docker (uses `geerlingguy/docker-${MOLECULE_DISTRO}-ansible:latest` images)
- **Config**: `molecule/default/molecule.yml`
- **Converge playbook**: `molecule/default/converge.yml` — references the role by its Galaxy name
- **Release-policy scenarios**: the three policies of `jellyfin_version` are split
  across the playbooks so every one runs in CI — `converge.yml` uses `present`,
  `converge-hardware.yml` uses `latest`, `converge-pinned.yml` pins a release.
  All are selected through `MOLECULE_PLAYBOOK`.
- Requires Docker running locally. The devcontainer includes docker-in-docker.
- Fedora 45+ targets ship Python 3.15, which ansible-core 2.21 cannot run modules on (only 2.22+ supports it, and 2.22 drops Python 3.12). `molecule/default/prepare.yml` bootstraps `python3.14` on those targets and `make test/fedora-45` sets `MOLECULE_PYTHON_INTERPRETER=/usr/bin/python3.14` (consumed by `molecule.yml`).

## CI workflow (`.github/workflows/ci.yml`)

Two jobs run on push/PR:
1. **Lint** — `make lint`
2. **Test** — `make test` across matrix: `debian12`, `debian13`, `ubuntu2204`, `ubuntu2404`, `ubuntu2604`, `fedora44`, `rockylinux10`

The hardware opt-in runs as its own **Test (hardware acceleration)** job on
`ubuntu2604`, not across the matrix: its driver packages come from `non-free`
(Debian) and `universe` (Ubuntu), which the plain Debian container images do not
enable. Run it locally with `make test/hardware` on an Ubuntu distro.

The bind addresses opt-in runs as its own **Test (bind addresses)** job on
`ubuntu2604` as well: the mechanism is the `network.xml` element, identical
across packaging families, so one distro catches rendering and listener
regressions. Run it locally with `make test/bind`.

The pinned release runs as its own **Test (pinned release)** job on `ubuntu2604`:
the Jellyfin APT repository keeps every release it has published, so the pin in
`converge-pinned.yml` stays resolvable, while RPM Fusion retires builds and has
no 12.x at all. Run it locally with `make test/pinned`, overriding the release
with `JELLYFIN_PIN_TEST_VERSION` on a distro whose repository has dropped it.

## Dependencies

Managed by [uv](https://docs.astral.sh/uv/): declared in `pyproject.toml`, pinned in `uv.lock`, installed into `.venv` by `make setup` (devcontainer does this automatically on create). Run everything through `uv run <tool>` or a `make` target. Never hand-edit `uv.lock` — change `pyproject.toml` (or run `uv add`/`uv lock`) and commit both files together; the lock also embeds the project name, so renaming the project requires a `uv lock` regeneration. Key versions: ansible-core 2.21, molecule 26.10, ansible-lint 26.11, yamllint 1.38. Python is pinned to 3.12 (`.python-version`); ansible-core is capped at `<2.22` because 2.22 drops Python 3.12 support.

## YAML linting

Config in `.yamllint`: extends default, line-length max 120 (warning level). Ignores `venv/` and `.venv/`.

## Conventions

- All YAML files start with `#SPDX-License-Identifier: MIT-0` header
- Standard Ansible role structure; add tasks to `tasks/main.yml`, defaults to `defaults/main.yml`
- `tasks/main.yml` uses `include_tasks: setup-{{ ansible_facts.os_family }}.yml` for OS-family-specific setup
- OS-family setup files: `tasks/setup-Debian.yml` (official Jellyfin APT repo via `deb822_repository`) and `tasks/setup-RedHat.yml` (RPM Fusion free repo via release RPM; asserts supported distro)
- Package install and service management live in `tasks/main.yml` per the conventions docs
- `jellyfin_version` is the only release knob and it is required: `present`, `latest`, or a release to pin. A pin names a *release*, `tasks/releases-<Family>.yml` resolves the *build* from the host's repository, and the install task then asks for exactly that version. Keep it that way: `apt`, `dnf` and `dnf5` accept no `version` parameter in ansible-core 2.21, so a version can only travel inside the package spec (`jellyfin=12.2+ubu2604`, `jellyfin-server-10.11.8-1.fc44`, separator from `jellyfin_package_spec_separator`) — and a wildcard spec is not a shortcut, because once a newer in-series candidate exists apt hands the raw wildcard to apt-get
- A pin installs every package in `jellyfin_release_packages`, never the metapackage alone: the `jellyfin` deb declares `Depends: jellyfin-server, jellyfin-web, jellyfin-ffmpeg8` without versions, so a 12.2 metapackage on its own sits happily on a 12.4 server. ffmpeg stays out of that set because it versions independently of the server (`jellyfin-ffmpeg6/7/8` on the deb, `ffmpeg >= 7.1` in the RPM)
- Facts to keep when touching the release path: the deb repository keeps every release it published (suffixed `+ubu2604`, `+deb13`) while RPM Fusion keeps only its current build and has no 12.x at all; `dnf5` skips a transaction whose target is older than what is installed (`is_newer_version_installed`) and reports success, which is why a pinned install passes `allow_downgrade`; Jellyfin 11.x/12.x releases are two-part (`12.2`) and 10.x releases three-part (`10.11.8`), so a pin must be quoted (YAML turns `10.10` into `10.1`)
- Hardware acceleration is opt-in and every task in that block is guarded by `jellyfin_hardware_acceleration`. Keep it that way: an unset opt-in must install no packages and write no files, and the values that work are per-GPU policy for the inventory, not a role default
- `templates/encoding.xml.j2` renders only the encoding elements the role owns and `vars/main.yml` mirrors them in `jellyfin_encoding_managed_elements`; `tasks/main.yml` compares that list with the file on disk instead of trusting the template diff, because Jellyfin re-saves the complete option document a few seconds after it starts. Keep the two in sync (the hardware scenario asserts the values, so drift between them fails the test)
- `handlers/main.yml` holds `Restart Jellyfin`, notified by the encoding template: GPU-related package and configuration changes only reach a running Jellyfin after a restart
- `molecule/default/converge.yml` includes a pre-task for updating apt cache on Debian and post-tasks verifying the `jellyfin` binary and service state
- **No invisible knobs**: every variable the role reads must appear in `defaults/main.yml`. Tunables get a working default; genuinely required variables get an empty placeholder (e.g. `plex_version: ""`) whose comment names the accepted values, and `tasks/main.yml` validates them with an `ansible.builtin.assert` so an unset or invalid value fails fast with an actionable message. `vars/main.yml` is only for internal constants the operator must never override
- `tasks/main.yml` is the orchestrator. Include `setup-{{ ansible_facts.os_family }}.yml` only when there is genuinely OS-specific work; otherwise include the role's shared task file directly
- Placeholder setup files: `tasks/setup-Debian.yml` and `tasks/setup-RedHat.yml` — delete both if the role needs no OS-specific setup (test-only dependencies then belong in the molecule converge pre-task)
- **Keep the role in scope**: do not install generic tools it only depends on (e.g. `unzip`, `curl`, `gnupg`). Assert each is present and fail with an actionable message; install it in the molecule converge pre-task for tests (see [Out-of-scope dependencies](#out-of-scope-dependencies))
- `molecule/default/converge.yml` includes a pre-task for updating apt cache on Debian and a post-task placeholder for verification

## Out-of-scope dependencies

A role installs and manages only its own target software. It must not pull in generic tools
it merely depends on to do its job — for example `unzip`, `curl`, or `gnupg`. Silently
installing such packages changes the host beyond the role's remit and can clash with choices
the operator has already made. Follow three rules instead:

- **The role checks, never installs.** Before using a dependency, assert it is available and
  fail with an actionable message that names the package to install.
- **Molecule provides it.** Install the tool in the converge pre-task
  (`molecule/default/converge.yml`), where test-only requirements already live.
- **README documents it.** List the requirement under *Requirements* so operators provision
  it themselves.

Example — a role that unpacks a `.zip` archive needs `unzip` (prefix the registered variable
with the role's `<role_name>_`):

```yaml
- name: Assert unzip is available on the target
  ansible.builtin.command: which unzip
  changed_when: false
  failed_when: false
  register: role_unzip_check

- name: Fail when unzip is missing
  ansible.builtin.fail:
    msg: >-
      This role requires the 'unzip' command on the managed host but it was not found in
      PATH. Install it first (Debian/Ubuntu: apt install unzip; RedHat: dnf install unzip).
  when: role_unzip_check.rc | default(2) != 0
```

```yaml
# molecule/default/converge.yml -> pre_tasks
- name: Install unzip for tests
  ansible.builtin.package:
    name: unzip
    state: present
```

## License

This role is licensed under MIT. See `LICENSE` file for details.

## Repository Management

- **Debian/Ubuntu**: See `CONVENTIONS-DEBIAN.md` for APT repository patterns (uses `deb822_repository`)
- **RedHat/CentOS/Rocky/Amazon Linux**: See `CONVENTIONS-REDHAT.md` for YUM/DNF repository patterns (uses `yum_repository`)

## Commit Messages

This role uses Conventional Commits format. See `.agents/skills/conventional-commits/SKILL.md` for the skill definition.

Trigger with: "commit these changes" or similar requests.
