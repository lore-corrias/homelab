# Homelab Router Ansible Project

This project manages the firewall of the pfSense router with [pfsensible.core](https://github.com/pfsensible/core). Everything it applies comes from the [homelab topology](../../homelab-topology/README.md):

- VLANs and their interfaces: the router's interfaces in `hosts.toml` and `networks.toml`
- Aliases: hosts with a `firewall_alias`, the Kubernetes load balancer, and `firewall.aliases`
- Interface groups, filter rules and WAN port forwards: `firewall.toml`
- A pass rule from Caddy for every proxied service and stream route on another network, generated from `services.toml`

The `pfsense_firewall` filter (`filter_plugins/pfsense_topology.py`) turns the topology into the modules' parameters, failing on unknown hosts, networks or services.

## Not managed

- The WAN and LAN interfaces (gateways, IPv6 tracking): a mistake there locks the router out
- Outbound NAT: pfsensible.core 0.7.1 drops the protocol of outbound rules and cannot set the outbound NAT mode
- Packages and what they own: pfBlockerNG (its aliases, rules and DNSBL port forwards are listed in `host_vars/router.yml` so purges skip them), Tailscale, Telegraf
- Rule order: new rules are appended to their interface, below pfBlockerNG's block rules

## Bootstrap

Ansible connects with SSH over the tailnet, so once:

1. Enable SSH with public keys only (System > Advanced > Admin Access) and add your public key to the `admin` user (System > User Manager)
2. Add the rule the playbook relies on by hand, with this exact description so the playbook adopts it: Firewall > Rules > Tailscale, pass TCP to "This Firewall" port 22, description `Allow SSH to the router from Tailscale for Ansible`
3. Check that `ssh admin@100.64.0.5` works
4. Take a backup (Diagnostics > Backup & Restore). It contains secrets: store it encrypted, never in this directory unencrypted

## Usage

```sh
ansible-galaxy collection install -r requirements.yml
ansible-playbook configure_router.yml --check --diff   # review first
ansible-playbook configure_router.yml
```

Every run is saved in Diagnostics > Backup & Restore > Config History, from where it can be reverted. If the router becomes unreachable, its console is available from Proxmox.

### First run

Against the configuration exported in November 2026 the first run:

- deletes the WAN rule `Allow all ipv4+ipv6 via pfSsh.php`, which lets the home network reach every network behind the router
- replaces the nine hand-written `Allow Caddy to reach ...` rules with the generated `Allow caddy to reach <service> on <host>` ones, matching the same traffic. The old `CWA` and `shelfmark` rules logged their matches, the generated ones do not
- adds the SSH rule from the bootstrap, if it is not there yet
- writes `keep state` explicitly on the two LAN rules and the source of `Allow router to Zero's Iperf server` as "LAN address" instead of `192.168.1.1`: both are equivalent

Once applied, the old names can be dropped from `pfsense_removed_rules`.

### Purging

By default the playbook only creates and updates what the topology declares. The `pfsense_purge_*` variables in `inventory/host_vars/router.yml` also delete the aliases, rules and VLANs it does not declare: enable them one at a time after a clean `--check --diff`. Before purging aliases, give `llm_vm` a `firewall_alias` named `OLLAMA_HOST`, otherwise that alias is deleted.

## Common changes

- A new service behind Caddy needs no firewall change: its rule is generated from `services.toml`
- A new VLAN needs a network in `networks.toml` and an interface on the router in `hosts.toml`, plus its rules in `firewall.toml`. In `--check` mode the new interface is not created, so the tasks referencing it fail until the first real run
