<div align="center">

<a href="https://www.reddit.com/r/cowboybebop/comments/hsxy77/ive_also_created_a_desktop_wallpaper_of_bebop/">![Homelab Header](./docs/assets/header.png)</a>

# Homelab

My (almost-)fully reproducible Homelab infrastructure-as-code! Thoroughly described on [my blog](https://lorecorrias.dev) :>

[![NixOS fleet](https://git.lorecorrias.dev/lore-corrias/homelab/badges/workflows/nix-ci.yml/badge.svg?branch=main)](https://git.lorecorrias.dev/lore-corrias/homelab/actions?workflow=nix-ci.yml)
[![Flux manifests](https://git.lorecorrias.dev/lore-corrias/homelab/badges/workflows/flux-ci.yml/badge.svg?branch=main)](https://git.lorecorrias.dev/lore-corrias/homelab/actions?workflow=flux-ci.yml)
[![Docker stacks](https://git.lorecorrias.dev/lore-corrias/homelab/badges/workflows/docker-ci.yml/badge.svg?branch=main)](https://git.lorecorrias.dev/lore-corrias/homelab/actions?workflow=docker-ci.yml)


## Tool Stack

_The stack of all the tools that make the lab keep working!_

| Tool | Used for | Config |
|---|---|---|
| ![NixOS](https://img.shields.io/badge/NixOS-5277C3?logo=nixos&logoColor=white) | The NixOS VMs and LXCs, built in CI and deployed with Colmena over the tailnet | [`nixos/`](./nixos/README.md) |
| ![OpenTofu](https://img.shields.io/badge/OpenTofu-844FBA?logo=opentofu&logoColor=white) | Creating the VMs, LXCs and bridges on Lancelot's Proxmox | [`tofu/lancelot/`](./tofu/lancelot/README.md) |
| ![Ansible](https://img.shields.io/badge/Ansible-EE0000?logo=ansible&logoColor=white) | Configuring the machines that don't run NixOS, and the pfSense firewall rules | [`ansible/`](./ansible/) |
| ![Talos](https://img.shields.io/badge/Talos-FF7300?logo=talos&logoColor=white) | The immutable OS of the Kubernetes nodes, upgraded by tuppr | [`kubernetes/talos/`](./kubernetes/talos/) |
| ![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?logo=kubernetes&logoColor=white) | The cluster running the self-hosted apps behind Traefik | [`kubernetes/`](./kubernetes/) |
| ![Flux](https://img.shields.io/badge/Flux-5468FF?logo=flux&logoColor=white) | Reconciling the cluster from the OCI artifact that CI publishes on main | [`kubernetes/clusters/homelab/`](./kubernetes/clusters/homelab/) |
| ![doco-cd](https://img.shields.io/badge/doco--cd-2496ED?logo=docker&logoColor=white) | Deploying the docker compose stacks on Zero with their configuration, using OCI artifacts | [`docker/zero/`](./docker/zero/) |
| ![doco-cd](https://img.shields.io/badge/Renovate-308BE3?logo=renovate&logoColor=white) | Managing the automatic updates of dependencies by committing new versions on the repo | [`renovate.json5`](./renovate.json5)

## Current Devices

_This is a list of all the devices that are used on the Homelab, together with the VMs running on them_

| Host | What it is | Managed by |
|---|---|---|
| **Lancelot** | Proxmox node | [OpenTofu](./tofu/lancelot/README.md) |
| ↳ [`caddy`](./nixos/hosts/caddy/README.md) | Reverse proxy | NixOS |
| ↳ [`docker-vm`](./nixos/hosts/docker-vm/README.md) | Docker laboratory | NixOS |
| ↳ [`forgejo-runner`](./nixos/hosts/forgejo-runner/README.md) | Forgejo Actions runner | NixOS |
| ↳ [`headscale`](./nixos/hosts/headscale/README.md) | Headscale + Headplane VPN | NixOS |
| ↳ `llm_vm` | Ollama, LiteLLM, LibreChat, Whisper | NixOS |
| ↳ [`router`](./ansible/router/README.md) | pfSense router | OpenTofu + Ansible |
| ↳ `k8s-controller` | Kubernetes control plane | [Talos](./kubernetes/talos/) |
| ↳ `k8s-worker1` | Kubernetes worker | [Talos](./kubernetes/talos/) |
| ↳ `k8s-worker2` | Kubernetes worker | [Talos](./kubernetes/talos/) |
| **Zero** | Raspberry Pi 5 | [Ansible](./ansible/zero/README.md) + doco-cd |
| **Gawain** | Oracle aarch64, Grafana + Prometheus + InfluxDB | [NixOS](./nixos/hosts/gawain/) |

</div>

## Development

The [devcontainer](./.devcontainer/README.md) gives a ready environment for testing the infrastructure files. For administering the homelab, `nix develop ./nixos#admin` provides every CLI the repository uses.

## Automatic Checks

The git repository has a couple of tools that manage automatic updates and checks for unencrypted, committed secrets.

### Hooks

The hook "`pre-commit`" reads every tracked `.sops.yaml` creation rule and verifies that each matching file contains SOPS encryption metadata. This hooks must be enabled after each clone:

```sh
git config core.hooksPath .githooks
```

### Actions

The workflows in `.forgejo/workflows/` run on `forgejo-runner`:

- `nix-ci.yml`, which detects the NixOS nodes that changed. They are built on PRs and deployed on pushes to `main` via Headscale and Colmena. In both cases it generates the SBOMs, and on `main` it publishes them to Dependency-Track
- `flux-ci.yml`, which renders the Kubernetes manifests and validates them with pluto and kubeconform. On `main` it publishes them as an OCI artifact and triggers the Flux reconciliation
- `docker-ci.yml`, which validates the Compose stacks of Zero and, on `main`, publishes them as the OCI artifact pulled by doco-cd (Forgejo and doco-cd itself are deployed from Forgejo's local copy of the repository instead)
