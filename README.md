# Homelab Topology

> [!NOTE]
> You can find more specifications on [my blog](https://lorecorrias.dev)

This repository contains the topology of my Homelab. It collects configurations for various different tools:

- OpenTofu, to deploy the infrastructure on Lancelot's Proxmox
- Ansible, to manage Zero
- Nix, for the configurations of my NixOS machines

## Current Devices

Currently, this repository declaratively manages various different hosts:

- With Nix:
    - [`nixos-caddy`](./lancelot/nixos-caddy/README.md): a linux LXC hosting `Caddy` as the lab's reverse proxy
    - [`nixos-docker`](./lancelot/nixos-docker/README.md): a VM running a Docker laboratory hosting various different services
    - [`nixos-git-runner`](./lancelot/nixos-git-runner/README.md): a linux LXC running the actions runner for Forgejo
    - [`nixos-headscale`](./lancelot/nixos-headscale/README.md): a linux LXC running Headscale + Headplane, for the homelab's VPN
- With OpenTofu:
    - [Lancelot's OpenTofu configurations](./lancelot/tofu/README.md), to define the specifics of the machine mentioned above
- With Ansible:
    - [Zero](./zero/README.md): the Ansible configuration of my Raspberry Pi 5

## Automatic Checks

The git repository has a couple of tools that manage automatic updates and checks for unencrypted, committed secrets.

### Hooks

The hook "`pre-commit`" reads every tracked `.sops.yaml` creation rule and verifies that each matching file contains SOPS encryption metadata. This hooks must be enabled after each clone:

```sh
git config core.hooksPath .githooks
```

### Actions

To manage automatic updates of these different tools, the git repository has a couple of additional actions, running on `nixos-git-runner`:

- [renovate](https://docs.renovatebot.com), a tool to manage automatic updates of dependencies. Renovate polls the status of tracked packages periodically and then opens a PR if an update is available
- `nix-build`, which runs if one of the NixOS machine has changed, to verify that the implemented changes do not break anything
- `sops`, to double-check that no secret has been committed unencrypted on the repo
