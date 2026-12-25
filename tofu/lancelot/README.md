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

## Manual Host Setup

These changes are made by hand on the Proxmox node. Tofu does not manage them,
so repeat them after reinstalling Lancelot.

### aarch64 emulation (binfmt)

CI builds `gawain` (aarch64) on the Forgejo runner, an unprivileged LXC on
Lancelot. The runner shares Lancelot's kernel, so the QEMU handler has to be
registered on the host:

```sh
apt install qemu-user-static qemu-user-binfmt
```

Check the registration on Lancelot. It must be `enabled` and have the `F` flag,
which lets it work inside containers that don't ship QEMU:

```sh
cat /proc/sys/fs/binfmt_misc/qemu-aarch64
```

Then check it from the runner; this should print `aarch64`:

```sh
docker run --rm --platform linux/arm64 alpine uname -m
```

The handler applies to every container on Lancelot. CI also sets
`extra-platforms = aarch64-linux` in
[`nix-ci.yml`](../../.forgejo/workflows/nix-ci.yml).
