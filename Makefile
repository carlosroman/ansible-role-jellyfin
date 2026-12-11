-include .env

MOLECULE_TEST ?= uv run molecule test

.PHONY : setup
setup :
	@(uv sync)

.PHONY : test
test :
	@(${MOLECULE_TEST})

.PHONY : test/ubuntu-2604
test/ubuntu-2604 :
	@(MOLECULE_DISTRO=ubuntu2604 ${MOLECULE_TEST})

.PHONY : test/ubuntu-2404
test/ubuntu-2404 :
	@(MOLECULE_DISTRO=ubuntu2404 ${MOLECULE_TEST})

.PHONY : test/ubuntu-2204
test/ubuntu-2204 :
	@(MOLECULE_DISTRO=ubuntu2204 ${MOLECULE_TEST})

.PHONY : test/debian-13
test/debian-13 :
	@(MOLECULE_DISTRO=debian13 ${MOLECULE_TEST})

.PHONY : test/debian-12
test/debian-12 :
	@(MOLECULE_DISTRO=debian12 ${MOLECULE_TEST})

.PHONY : test/rocky-10
test/rocky-10 :
	@(MOLECULE_DISTRO=rockylinux10 ${MOLECULE_TEST})

.PHONY : test/fedora-45
test/fedora-45 :
	@(MOLECULE_DISTRO=fedora45 MOLECULE_PYTHON_INTERPRETER=/usr/bin/python3.14 ${MOLECULE_TEST})

# Hardware acceleration opt-in variant (molecule/default/converge-hardware.yml).
.PHONY : test/hardware
test/hardware :
	@(MOLECULE_PLAYBOOK=converge-hardware.yml ${MOLECULE_TEST})

.PHONY : test/hardware/ubuntu-2604
test/hardware/ubuntu-2604 :
	@(MOLECULE_DISTRO=ubuntu2604 MOLECULE_PLAYBOOK=converge-hardware.yml ${MOLECULE_TEST})

# Bind addresses opt-in variant (molecule/default/converge-bind.yml).
.PHONY : test/bind
test/bind :
	@(MOLECULE_PLAYBOOK=converge-bind.yml ${MOLECULE_TEST})

.PHONY : test/bind/ubuntu-2604
test/bind/ubuntu-2604 :
	@(MOLECULE_DISTRO=ubuntu2604 MOLECULE_PLAYBOOK=converge-bind.yml ${MOLECULE_TEST})

.PHONY : test/all
test/all : test/ubuntu-2604
test/all : test/ubuntu-2404
test/all : test/ubuntu-2204
test/all : test/debian-13
test/all : test/debian-12
test/all : test/fedora-45
test/all : test/rocky-10

.PHONY : lint
lint :
	@(uv run yamllint .)
