Jellyfin
========

Ansible role that installs and manages [Jellyfin](https://jellyfin.org), the free
and open source media server.

Installation sources
--------------------

Jellyfin stopped publishing official RPM packages after version 10.9, so this
role uses different repositories depending on the platform:

| Platform | Source |
|---|---|
| Debian 12/13, Ubuntu 22.04+ | Official Jellyfin APT repository (`repo.jellyfin.org`), same as `install-debuntu.sh` |
| Fedora, RHEL/Rocky/AlmaLinux 10+ | Community packages from [RPM Fusion](https://rpmfusion.org) (free repository) |
| Debian 11, EL9, Amazon Linux | Not supported — no usable package sources exist; use a [container](https://jellyfin.org/docs/general/installation/container/) instead |

Requirements
------------

- ansible-core >= 2.15 (for `ansible.builtin.deb822_repository`)
- Target reachable via SSH with privilege escalation
- An explicit `jellyfin_version` policy (see [Release policy](#release-policy))

Role Variables
--------------

| Variable | Default | Description |
|---|---|---|
| `jellyfin_version` | **required** | Release policy: `present`, `latest`, or a release to pin such as `12.2` |
| `jellyfin_package` | `jellyfin` | Package name to install |
| `jellyfin_release_packages` | `jellyfin_package`, `jellyfin-server`, `jellyfin-web` | Packages carrying the release; a pin applies to all of them |
| `jellyfin_service_name` | `jellyfin` | Service name |
| `jellyfin_service_state` | `started` | Desired service state |
| `jellyfin_service_enabled` | `true` | Enable service at boot |
| `jellyfin_bind_addresses` | `[]` | IP addresses the server listens on; empty means the role does not touch the network configuration |
| `jellyfin_apt_repo_os` | derived | APT repo component: `debian` or `ubuntu` |
| `jellyfin_apt_release` | distro codename | APT repo suite (codename of the upstream release) |
| `jellyfin_apt_uri` | `https://repo.jellyfin.org/<os>` | Jellyfin APT repository URI |
| `jellyfin_apt_gpg_key` | official key URL | GPG key URL used to sign the APT repository |
| `jellyfin_rpmfusion_release_rpm` | derived | RPM Fusion free release package URL (Fedora or EL variant) |
| `jellyfin_rpmfusion_gpg_key` | derived | RPM Fusion GPG key URL used to sign the release package |
| `jellyfin_hardware_acceleration` | `""` | Hardware acceleration type (`vaapi`, `qsv`, `nvenc`, `amf`, `v4l2m2m`, `videotoolbox`, `rkmpp`, `none`); empty means the role does not touch the encoding configuration |
| `jellyfin_config_dir` | `/etc/jellyfin` | Server configuration directory, from the package's `JELLYFIN_CONFIG_DIR`; `encoding.xml` is rendered here |
| `jellyfin_vaapi_device` | `/dev/dri/renderD128` | VA-API render node to transcode on |
| `jellyfin_allow_hevc_encoding` | `false` | Allow HEVC hardware encoding |
| `jellyfin_allow_av1_encoding` | `false` | Allow AV1 hardware encoding |
| `jellyfin_hardware_decoding_codecs` | `["h264", "hevc"]` | Codecs decoded on the GPU (empty list = decode on the CPU) |
| `jellyfin_tonemapping` | `""` | HDR tone mapping: `""` (off), `opencl`, or `vpp` |
| `jellyfin_install_gpu_packages` | `true` | Install the Debian-family GPU runtime packages along with the opt-in |
| `jellyfin_gpu_packages_debian` | derived | Those packages (`intel-media-va-driver-non-free`, `vainfo`, plus `intel-opencl-icd` for OpenCL tone mapping) |

Release policy
--------------

`jellyfin_version` is required and sets the upgrade policy:

| Value | Behaviour |
|---|---|
| `present` | Install the newest release once; the role never upgrades. |
| `latest` | Upgrade whenever the repository publishes a newer release. The package metadata is refreshed on every run, so a release published yesterday is visible today. |
| `12.2` | Pin an explicit release. 11.x and 12.x releases are two-part (`12.2`), the 10.x line is three-part (`10.11.8`). Quote the value: YAML reads an unquoted `10.10` as the number `10.1`. |

A pin names the **release**; the role resolves the **build** that carries it on
each host and installs exactly that — `12.2+ubu2604` on Ubuntu 26.04,
`12.2+deb13` on Debian 13, `10.11.8-1.fc44` from RPM Fusion. One inventory value
therefore means the same release on every platform, and a release nobody
publishes stops the play instead of failing inside the package manager:

```
jellyfin_version '12.3' matches no Jellyfin build in this host's repository. A
pin names a whole release ('12.2', not '12'; '10.11.8', not '10.11'), and not
every repository carries every upstream release - RPM Fusion has no Jellyfin
12.x build. This repository offers: 12.4+ubu2404, 12.2+ubu2404, 12.1+ubu2404,
12.0+ubu2404, 10.11.11+ubu2404, 10.11.10+ubu2404, 10.11.9+ubu2404, ...
```

Things worth knowing before you choose a value:

- **A pin covers every package that carries the release, not just the one you
  named.** `jellyfin` is a metapackage, and its deb declares
  `Depends: jellyfin-server, jellyfin-web, jellyfin-ffmpeg8` with no versions, so
  pinning the metapackage alone leaves apt free to resolve the components to
  their newest candidates: a 12.2 metapackage running on a 12.4 server. The role
  pins the whole set in `jellyfin_release_packages`. ffmpeg is deliberately not
  in it, because it versions independently of the server
  (`jellyfin-ffmpeg6/7/8` on the deb, a plain `ffmpeg >= 7.1` in the RPM): there
  is no ffmpeg build carrying a Jellyfin release number.
- **`latest` is only as current as the repository, and the two repositories are
  not at the same place.** The official Jellyfin APT repository is on 12.x; RPM
  Fusion has no 12.x build at all, so on Fedora and EL `latest` is the newest
  build RPM Fusion has packaged (the 10.11.x line today) and pinning `12.2`
  fails there, listing what it does have. Track the packaging difference, not
  the upstream announcement, when you standardise a fleet across families.
- **Moving a pin forward upgrades in place; moving it back is a downgrade, and
  Jellyfin's database migration only goes one way.** The role passes the
  downgrade flag so a rolled-back pin converges rather than being quietly
  refused — dnf5 in particular resolves the transaction, decides the installed
  release is newer, and reports success with nothing done. But a data directory
  written by a newer release will not open under an older one, so a real
  rollback means restoring the data directory alongside the package. Pin before
  the release you would not want to arrive, and take the upgrade deliberately.
- **The role never removes Jellyfin.** There is no value of `jellyfin_version`
  that uninstalls, so a typo in a version string cannot take a media server down;
  removal is a playbook you write on purpose.

Hardware acceleration
---------------------

A fresh Jellyfin has hardware encoding switched off, and the only way to turn it
on has been the web dashboard — which means the setting is invisible to
configuration management and disappears with the host. This role therefore
offers an opt-in: leave `jellyfin_hardware_acceleration` empty (the default) and
the role neither writes `encoding.xml` nor installs driver packages, exactly as
before the option existed. Set it and the role renders the hardware-relevant
subset of `encoding.xml`, installs the Debian-family GPU runtime packages
(`jellyfin_install_gpu_packages: false` opts out of that part), and restarts
Jellyfin when either changes.

The values are deliberately not defaulted for you: which codecs a GPU can encode
and whether its driver implements VPP tone mapping depend on the exact hardware,
so the role ships the mechanism and your inventory ships the policy.

```yaml
- name: Install Jellyfin media server with VA-API transcoding
  hosts: media_servers
  become: true
  vars:
    jellyfin_version: present
    jellyfin_hardware_acceleration: vaapi
    jellyfin_vaapi_device: /dev/dri/renderD128
    jellyfin_allow_hevc_encoding: true
    jellyfin_hardware_decoding_codecs:
      - h264
      - hevc
    jellyfin_tonemapping: opencl
  roles:
    - role: carlosroman.jellyfin
```

Things worth knowing before you pick values:

- **An encoder the GPU does not have is a failure, not a fallback.** Enabling
  `jellyfin_allow_av1_encoding` on hardware without an AV1 encoder (Alder Lake-N,
  for instance, decodes AV1 but cannot encode it) makes Jellyfin emit
  `av1_vaapi` transcodes that exit with an error instead of falling back to
  software. Check your GPU, not the dashboard's list of checkboxes.
- **VPP tone mapping needs driver support.** Intel's iHD driver does not
  implement `tonemap_vaapi` as of 26.1.2, and Jellyfin answers
  `EnableVppTonemapping=true` by quietly using the OpenCL chain instead. OpenCL
  tone mapping works wherever an OpenCL ICD exists, which is why the role
  installs `intel-opencl-icd` when `jellyfin_tonemapping` is `opencl`: without an
  ICD, tone mapping is silently dead.
- **The Debian-family packages need the right repository components.**
  `intel-media-va-driver-non-free` and `intel-opencl-icd` live in `non-free`
  (Debian) or `universe` (Ubuntu). Where you cannot enable them, set
  `jellyfin_install_gpu_packages: false` and provide the driver stack yourself.
- **The RedHat family renders the configuration only.** RPM Fusion's GPU driver
  packaging varies by release and vendor (`libva-intel-media-driver` on Fedora,
  no Intel OpenCL ICD on EL), so that family gets the file and keeps its driver
  choices with the operator.
- **Inside a container, the device has to be usable by the `jellyfin` user.** A
  passed-through render node is created `root:root 0660`, so grant the daemon's
  group access (in LXC, the `gid:` of the device entry) and verify with
  `su -s /bin/sh jellyfin -c vainfo`. If the device is missing or unusable
  Jellyfin still starts and software-transcodes, which is what the role's
  hardware scenario asserts (`make test/hardware`, run with no `/dev/dri` at
  all). Monitoring with `intel_gpu_top` belongs on the host: its perf PMU is not
  reachable from an unprivileged container.
- **The dashboard stops being the source of truth for these settings.** The
  rendered file carries a comment saying so, and an edit to one of them in the UI
  is reverted by the next converge — drift becomes an Ansible diff instead of a
  silent regression found at the next rebuild. Only these elements are managed:
  `HardwareAccelerationType`, `VaapiDevice`, `EnableHardwareEncoding`,
  `AllowHevcEncoding`, `AllowAv1Encoding`, `EnableTonemapping`,
  `EnableVppTonemapping`, `HardwareDecodingCodecs`.
- **Settings outside that list survive a converge that changes nothing, but not
  a rewrite.** The role writes only the managed elements and Jellyfin's
  serializer supplies a default for everything the file omits, which is what
  keeps the managed set small and the file valid across upstream versions;
  Jellyfin then re-saves the complete option document shortly after it starts, so
  the steady-state file is that expanded document carrying these values. When a
  managed value reverts, though, the rewrite drops the unmanaged elements and
  Jellyfin refills them with its own defaults (measured on 12.4: a
  dashboard-chosen `H264Crf` of 20 came back as 23). If a non-default value for
  something outside the managed set matters to you, add that element to the role
  or accept Jellyfin's default — a dashboard-only value is not durable.
- **Turning the opt-in off again leaves the file in place.** The role never
  deletes `encoding.xml`, so remove the variable only when you are content for
  the dashboard to own those settings again.

Bind addresses
--------------

By default the role does not touch Jellyfin's network configuration and the
server listens on every interface, as before this option existed. Set
`jellyfin_bind_addresses` to a list of IP addresses and the role manages the
`LocalNetworkAddresses` element of `network.xml`, so from the next start
Jellyfin listens only there; `['127.0.0.1']` is the common case, where a
co-located reverse proxy owns the public entry point and loopback is its
backend. The opt-in restarts Jellyfin when the rendered list changes, because
the server opens its listeners at startup and keeps them for the life of the
process.

```yaml
- name: Install Jellyfin behind a same-host reverse proxy (HTTPS-only)
  hosts: media_servers
  become: true
  vars:
    jellyfin_version: present
    jellyfin_bind_addresses:
      - 127.0.0.1
  roles:
    - role: carlosroman.jellyfin
```

Things worth knowing before you set it:

- **`network.xml` is the mechanism because 12.4 has nothing else.** The
  ServiceCLI carries no bind flag (`jellyfin --help` on the 12.4.0.0 deb
  lists only the directory, ffmpeg, service, package-name,
  published-server-url, nonetchange and restore options), so a unit override
  or `JELLYFIN_ADDITIONAL_OPTS` would have nothing to pass; and managing the
  package's `/etc/default/jellyfin` conffile wholesale would mean owning its
  unrelated launch variables for a setting `LocalNetworkAddresses` already
  models. Upstream's own words on the property: "Gets or sets the interface
  addresses which Jellyfin will bind to. If empty, all interfaces will be
  used" (`NetworkConfiguration.cs`, tag v12.4), and the per-address Kestrel
  binding honours it (`NetworkManager.FilterBindSettings` plus
  `WebHostBuilderExtensions.SetupJellyfinWebServer`, tag v12.4).
- **Entries must be IP literals.** Upstream's parser also accepts interface
  names, but an entry that matches no interface drops the interfaces it would
  have kept, and the server then falls back to binding every interface — the
  opposite of the point. The role rejects anything that is not an IPv4 or
  IPv6 literal so that fail-open path cannot be reached by a typo.
- **Loopback binds are safe by construction.** `FilterBindSettings`
  synthesises the `lo` entry when `127.0.0.1` (or `::1`) is requested, so the
  server always keeps the in-host listener its own health endpoints need —
  this is what lets a proxy on the same host depend on the backend while the
  LAN address goes dark.
- **The rewrite caveat is the same as for `encoding.xml`.** The role writes
  only the managed element and Jellyfin re-saves the complete option document,
  so the expanded file holding these addresses is the steady state; but a
  rewrite drops elements outside the managed set, and the first-launch
  wizard's network settings live in this file. If a non-default network value
  outside `LocalNetworkAddresses` matters to you, add that element to the role
  or accept Jellyfin's default after the next rewrite — a dashboard-only
  value is not durable.
- **Turning the opt-in off again leaves the file in place**, exactly like the
  hardware option: the role never deletes `network.xml`, and removing the
  variable hands the dashboard the settings back without reopening the
  listeners (Jellyfin re-reads the retained `LocalNetworkAddresses` at its
  next start until a rewrite clears it).
- **A bind list with no proxy in front is how people lock themselves out.**
  `['127.0.0.1']` on a host with nothing on the public ports means the only
  way in is a shell on the box. Ship the proxy (or keep the opt-in unset) and
  gate the cutover in your playbook if clients are live.

Dependencies
------------

None.

Example Playbook
----------------

```yaml
- name: Install Jellyfin media server
  hosts: media_servers
  become: true
  vars:
    jellyfin_version: present
  roles:
    - role: carlosroman.jellyfin
```

Held at a release you have decided is good, which is the value of the pin being
resolved per host: the same play installs `12.2+ubu2604` on Ubuntu and
`12.2+deb13` on Debian.

```yaml
- name: Install Jellyfin media server at a pinned release
  hosts: media_servers
  become: true
  vars:
    jellyfin_version: "12.2"
  roles:
    - role: carlosroman.jellyfin
```

License
-------

MIT
