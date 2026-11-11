# Homelab Topology

> [!NOTE]
> You can find more specifications on [my blog](https://lorecorrias.dev)

This repository contains the topology of my Homelab. It collects configurations for various different tools:

- OpenTofu, to deploy the infrastructure on Lancelot's Proxmox
- Ansible, to manage Zero and the pfSense router's firewall
- Nix, for the configurations of my NixOS machines

## Current Devices

Currently, this repository declaratively manages various different hosts:

- With Nix:
    - [`caddy`](./nixos/hosts/caddy/README.md): a NixOS VM hosting `Caddy` as the lab's reverse proxy
    - [`docker-vm`](./nixos/hosts/docker-vm/README.md): a VM running a Docker laboratory hosting various different services
    - [`forgejo-runner`](./nixos/hosts/forgejo-runner/README.md): a linux LXC running the actions runner for Forgejo
    - [`headscale`](./nixos/hosts/headscale/README.md): a linux LXC running Headscale + Headplane, for the homelab's VPN
- With OpenTofu:
    - [Lancelot's OpenTofu configurations](./tofu/lancelot/README.md), to define the specifics of the machine mentioned above
- With Ansible:
    - [Zero](./ansible/zero/README.md): the Ansible configuration of my Raspberry Pi 5
    - [Router](./ansible/router/README.md): the firewall of the pfSense router, generated from the topology

## Automatic Checks

The git repository has a couple of tools that manage automatic updates and checks for unencrypted, committed secrets.

### Hooks

The hook "`pre-commit`" reads every tracked `.sops.yaml` creation rule and verifies that each matching file contains SOPS encryption metadata. This hooks must be enabled after each clone:

```sh
git config core.hooksPath .githooks
```

### Actions

To manage automatic updates of these different tools, the git repository has a couple of additional actions, running on `nixos-forgejo-runner`:

- [renovate](https://docs.renovatebot.com), a tool to manage automatic updates of dependencies. Renovate polls the status of tracked packages periodically and then opens a PR if an update is available
- `nix-build`, which runs if one of the NixOS machine has changed, to verify that the implemented changes do not break anything
- `sops`, to double-check that no secret has been committed unencrypted on the repo
