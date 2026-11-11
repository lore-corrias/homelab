# Homelab Router Ansible Project

This ansible repository manages the pfSense instance. All configs are inside the [homelab topology](../../homelab-topology/README.md), specifically:

- VLANs and their interfaces: `hosts.toml` and `networks.toml`
- Aliases: `firewall.toml`
- Interface groups, filter rules and WAN port forwards: `firewall.toml`
- A pass rule from Caddy for every proxied service and stream route on another network, generated from `services.toml`

The `pfsense_firewall` filter (`filter_plugins/pfsense_topology.py`) turns the topology into the modules' parameters, failing on unknown hosts, networks or services.

## Not managed

- The WAN and LAN interfaces (gateways, IPv6 tracking), for seucirty and reliability
- Outbound NAT
- Packages and what they own
- Rule order

## Setup

To run the Ansible module on a fresh pfSense install

1. Enable SSH with public keys only (System > Advanced > Admin Access) and add your public key to the user set as `ansible_user` (System > User Manager)
2. Install the sudo package (System > Package Manager) and, in System > sudo, let that user run commands as `root`. With "No Password" unticked, run the playbook with `-K` to type the password
    - If necessary, install any other package like Tailscale for VPN connection 
3. Add the rule the playbook relies on by hand, with this exact description so the playbook adopts it: 
    - Firewall > Rules > Tailscale, pass TCP to "This Firewall" port 22, description `Allow SSH to the router from Tailscale for Ansible`
4. Check that `ansible router -m ansible.builtin.command -a id` prints `uid=0(root)`
5. Take a backup (Diagnostics > Backup & Restore).

## Usage

```sh
ansible-galaxy collection install -r requirements.yml
ansible-playbook configure_router.yml --check --diff   # review first
ansible-playbook configure_router.yml
```

### Purging

By default the playbook only creates and updates what the topology declares. The `pfsense_purge_*` variables in `inventory/host_vars/router.yml` also delete the aliases, rules and VLANs it does not declare: enable them one at a time after a clean `--check --diff`. Before purging aliases, give `llm_vm` a `firewall_alias` named `OLLAMA_HOST`, otherwise that alias is deleted.

## Common changes

- A new service behind Caddy needs no firewall change: its rule is generated from `services.toml`
- A new VLAN needs a network in `networks.toml` and an interface on the router in `hosts.toml`, plus its rules in `firewall.toml`. In `--check` mode the new interface is not created, so the tasks referencing it fail until the first real run
