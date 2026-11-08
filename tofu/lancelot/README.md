# Lancelot's Infra

> [!NOTE]
> You can find more specifications on [my blog](https://lorecorrias.dev)

The infrastructure specifications for Lancelot, the main core of my Homelab hosting a Proxmox node. 

## Shared Topology

Network, host identity, and public service facts are read from the shared
`homelab-topology/*.toml` inventory through the TOML provider, one data source
instance per file merged into `local.topology`. The default source is the
sibling checkout at `../../homelab-topology`; set the `topology_dir` variable
when a pinned checkout lives elsewhere. Credentials
and other secrets remain in the SOPS-encrypted `.env` file.

## Terraform

The Terraform files contain the specifications for each VM under Lancelot, whose specifications are saved under different repos:

- [nixos-caddy](https://git.lorecorrias.dev/lore-corrias/lancelot-caddy): a VM with NixOS hosting the reverse proxy of the homelab
- [nixos-docker](https://git.lorecorrias.dev/lore-corrias/lancelot-docker): a VM with NixOS hosting a small docker laboratory
