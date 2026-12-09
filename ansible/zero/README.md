# Homelab Zero Ansible Project

> [!NOTE]
> You can find more specifications on [my blog](https://lorecorrias.dev)

This repository contains the Ansible configurations for Zero, my Raspberry Pi 5, running Raspbian.

## Roles

This Ansible repository contains a number of roles, which are run from the `configure_pi.yml`:

- `setup-apt`: installs required packages for the other roles, like `ZFS`, and sets up `unattended-upgrades`
- `setup-boot`: tweaks a couple of configurations under `config.txt` to mount the SATA head and disable WiFi + Bluetooth
- `setup-dococd`: runs [doco-cd](https://doco.cd), which deploys the Compose stacks in `docker/zero/` (Forgejo from Forgejo's own copy of this repository, the others from the OCI artifact CI publishes)
- `setup-docker`: installs docker in rootless mode, adding a new `rootless_docker` user
- `setup-firewall`: configures a firewall with `nftables`
- `setup-sanoid`: configures [Sanoid](https://github.com/jimsalterjrs/sanoid), an utility to snapshot disks automatically
- `setup-zfs-storage`: creates a RAID 1 pool of 2 disks, identified by their label, and creates datasets for single services (forgejo, docker, etc.)
- `setup-zfs-exporter`: installs the Prometheus exporter that reports ZFS pool and dataset metrics

Zero-specific variables are under `inventory/host_vars/zero.yml`. Shared
network, host, and service values are loaded from the pinned
`homelab-topology/*.toml` checkout.

## Directory Structure

```shell
 ansible-project/
 |── .github/
 |    └── workflows/
 |        └── tests.yml
 |    └── ansible-code-bot.yml
 |── roles/
 |── inventory/
 |   |── hosts.yml
 |   |── argspec_validation_inventory.yml
 |   └── host_vars/
 |── ansible-navigator.yml
 |── ansible.cfg
 |── configure_pi.yml
 |── README.md
```
