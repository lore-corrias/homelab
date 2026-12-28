# Homelab Topology

This directory holds a TOML configuration that defines the current topology of the Homelab, so that it can act as a single source of truth among different tools that require the same variables.

## Files

The topology is split into one file per section. Every consumer reads all the `*.toml` files in this directory and merges their top-level keys:

| File | Sections |
|---|---|
| `site.toml` | `site`, `ssh` |
| `monitoring.toml` | `monitoring` |
| `proxmox.toml` | `proxmox` |
| `networks.toml` | `networks` |
| `hosts.toml` | `hosts` |
| `kubernetes.toml` | `kubernetes` |
| `services.toml` | `services`, `stream_routes` |
| `firewall.toml` | `firewall` |
| `maintenance.toml` | `maintenance` |

The merge is shallow: a top-level section must be defined in exactly one file. The NixOS flake (`nixos/flake.nix`) aborts evaluation when two files define the same section, while OpenTofu and Ansible silently keep one of them, so rely on the Nix build in CI to catch mistakes. New files must be tracked by git (at least with `git add --intent-to-add`) before Nix can see them.

## Structure

The TOML is structured among some main roots:

### Site

The main section holding general values, such as:

- The `base_domain` for services using the reverse proxy
- The `time_zone`
- The `tailnet_subdomain`, to reach Tailscale clients using their hostname

### SSH 

Holds the public SSH key of the administrator

### Monitoring

Contains the values required for grafana + prometheus to scrape monitoring from N hosts:

- `scrape_interval`: the default interval used by Prometheus to scrape listed hosts
- `targets.<target_name>`: the actual target to be scraped. Lists:
    - `job`: the Prometheus job under which results of the scrape are saved
    - `address`: the host reachable by Prometheus to scrape metrics
    - `port`: the port reachable by Prometheus to scrape metrics
    - `scheme`: the scheme used by Prometheus to scrape metrics. Defaults to `http` **(optional)**
    - `labels`: an optional map of labels added in the Prometheus job to identify results
- `ping.<host_name>`: the tailnet name Gawain's Blackbox exporter pings for a host. `hosts.<host_name>` must exist

### Proxmox

Contains the configuration of the Proxmox node:

- `node_host`: the hostname of the node running Proxmox
- `node_name`: the name of the Proxmox node
- `homelab_bridge`: the name of the bridge to the homelab network
- `homelab_bridge_ports`: a list of the hardware ports to the homelab network
- `wan_bridge`: a string containing the name of the bridge to the WAN
- `wan_bridge_ports`: a list of the hardware ports to the WAN

### Networks

Contains the (virtual) networks of the homelab:

- `networks.<network_name>`: the configuration of the network `<network_name>`:
    - `vlan_id`: a number containing the ID of the VLAN **(optional)**
    - `cidr`: a string containing the CIDR grouping hosts under the network
    - `gateway`: a string containing the address of the gateway of the network
    - `dns_servers`: a list of strings containing the DNS servers of the network **(optional)**

### Hosts

Contains the definition of the hosts running in the homelab:

- `hosts.<host_name>`:
    - `enabled`: a boolean telling whether the host currently exists in the homelab
    - `hostname`: a string containing the hostname
    - `primary_interface`: a string with the name of the primary network interface of the host. `hosts.<host_name>.interfaces.<primary_interface>` must be defined
    - `vpn_ip`: a string with the address of the host in Tailscale, if connected **(optional)**
    - `colmena_managed`: a boolean telling whether the host is deployed by the Colmena hive in `nixos/flake.nix`. Defaults to `false` **(optional)**
    - `kind`, `managers`: placeholders for the planned `guren` host, not consumed yet **(optional)**
    - `firewall_alias`: the pfSense host alias holding the host's primary address, as `{ name, descr }`. Firewall rules referencing the host use the alias **(optional)**
    - `hosts.<host_name>.interfaces.<interface>`: a map with the configuration of a network interface:
        - `network`: a string with the name of the network. `networks.<network>` must exist
        - `address`: a string with the address of this interface
        - `prefix_length`: a number with the length of the network prefix of the address
        - `pfsense_descr`: on the router, the name of the interface in pfSense. The interface key is the pfSense port with `.` written as `_`: `vtnet1_10` is VLAN 10 on `vtnet1`, and its suffix must match the network's `vlan_id` **(router only)**
        - `vlan_descr`: on the router, the description of the VLAN carrying the interface **(optional, router only)**

### Services

Contains the definition of the services under the homelab hosts:

- `services.<service_name>`:
    - `subdomain`: a string containing the subdomain used to connect to the service with Caddy, if possible **(optional)**
    - `host`: a string containing the host running the service. `hosts.<host>` must exist. Not needed for Kubernetes services **(optional)**
    - `port`: a number containing the port at which the service listens for connections. Not needed for Kubernetes services **(optional)**
    - `visibility`: a string describing whether the service is reachable only via VPN or not. If not configured, access is allowed via Internet. **(optional)**
    - `caddy_target`: `kubernetes` when the service is exposed by Traefik in the cluster instead of Caddy. Defaults to `direct` **(optional)**
    - `caddy_managed`: set to `false` to keep Caddy from generating a virtual host for the service. Defaults to `true` **(optional)**
    - `vpn_ip`: a Tailscale address Caddy proxies to instead of the host's primary address **(optional)**
    - `upstream_scheme`: the scheme Caddy uses to connect to the service, `http` or `https`. Defaults to `http` **(optional)**
    - `upstream_tls_skip_verify`: set to `true` to skip verifying the service's TLS certificate, e.g. when it is self-signed. Only meaningful with `upstream_scheme = "https"`. Defaults to `false` **(optional)**
    - `probe`: set to `false` to keep Gawain's Blackbox exporter from probing the service. Defaults to `true` for services with a `subdomain` **(optional)**
    - `probe_path`: the path the probe requests over HTTPS, which must answer with a 2xx status. Defaults to `/` **(optional)**
    - `path_prefix`: a path under which the service is served on another service's domain **(optional)**

### Stream routes

Contains raw TCP routes proxied by Caddy's layer4 module:

- `stream_routes.<route_name>`:
    - `listen_port`: a number containing the port Caddy listens on
    - `host`: a string containing the host receiving the traffic. `hosts.<host>` must exist
    - `port`: a number containing the port on the target host
    - `visibility`: same meaning as for services **(optional)**

### Kubernetes

Contains the sizing of the Talos cluster provisioned by OpenTofu:

- `configs`: the hostnames of the controller and the workers, plus the list of worker keys
- `controller`, `workers.<worker>`: `cpu_cores`, `memory_size` (MiB) and `disk_size` (GiB) of each node. Workers also have a `worker_index`, added to the base VM ID
- `load_balancer.address`: the address of the cluster load balancer
- `load_balancer.firewall_alias`: the pfSense host alias holding the load balancer's address, as `{ name, descr }` **(optional)**
- `traefik.vpn_ip`: the Tailscale address of Traefik

### Firewall

Contains the policy of the pfSense router, applied by [`ansible/router`](../ansible/router/README.md):

- `host`: the host running pfSense. Its interfaces (see Hosts) become the pfSense interfaces and VLANs
- `reverse_proxy`: the reverse proxy host. A pass rule from it is generated for every service with a `subdomain` or `path_prefix`, a `host` and a `port` (except Kubernetes services, `vpn_ip` upstreams and `caddy_managed = false`) and for every stream route, when the target host sits on another network than the proxy
- `interface_groups.<NAME>`: `descr` and the `networks` grouped under the interface group
- `aliases.<NAME>`: `type` (`host`, `network`, `port`), `descr`, and the content as literal `addresses` and/or `networks` (their CIDR)
- `rules`: a list of filter rules:
    - `interface`: a network name, an interface group, or a group managed by a pfSense package (e.g. `Tailscale`)
    - `name`: the rule's description, which identifies it in pfSense
    - `action` (default `pass`), `protocol` (default `any`), `ipprotocol` (default `inet`), `log` (default `false`) **(optional)**
    - `source`, `destination`: `any` (default), `self`, `host:<host>`, `alias:<NAME>`, `net:<network>` or `ip:<network>` (the router's address on it), optionally negated with `!` **(optional)**
    - `port`: the destination port, as a number, `service:<service>` or `monitoring:<target>` **(optional)**
- `port_forwards`: a list of WAN port forwards, each with `name`, `interface`, `protocol` (default `tcp`), the external `port`, the `target` (an address as in rules) and `target_port`, plus an optional `natreflection`

### Maintenance

Contains the limits used by the periodic cleanup of the machines. Sizes and durations are strings with a unit suffix, since TOML has none:

- `nix`: the cleanup of the Nix store and the bootloader, applied by [`nixos/modules/cleanup.nix`](../nixos/modules/cleanup.nix) on every NixOS node:
    - `max_generations_age`: generations older than this are deleted by the weekly garbage collection, e.g. `"14d"`
    - `min_free`: the garbage collection starts when the free disk space drops below this size, in bytes, e.g. `1610612736` (1.5 GiB)
    - `max_free`: the garbage collection stops once this much disk space is free, in bytes, e.g. `4294967296` (4 GiB)
    - `bootloader_limit`: the maximum number of entries kept in the bootloader, as a number
- `docker`: the cleanup of the Docker hosts, never including volumes:
    - `image_max_age`: unused images older than this are removed, e.g. `"168h"`
    - `cache_size`: the maximum size of the build cache, e.g. `"2G"`
- `general`: options valid for every host:
    - `journal_size_limit`: the maximum size of the systemd journal, e.g. `"300M"`

## Style

Small entries (networks, interfaces, services) are written as single-line inline tables. Inline tables cannot span multiple lines or be extended later in the file, so switch an entry back to a `[section]` table when it grows too long.
