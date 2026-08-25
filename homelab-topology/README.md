# Homelab Topology

This directory holds a TOML configuration that defines the current topology of the Homelab, so that it can act as a single source of truth among different tools that require the same variables.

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
    - `scheme`: the scheme used by Prometheus to scrape metrics
    - `labels`: an optional map of labels added in the Prometheus job to identify results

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
    - `hostname`: a string containing the hostname
    - `primary_interface`: a string with the name of the primary network interface of the host. `hosts.<host_name>.interfaces.<primary_interface>` must be defined
    - `vpn_ip`: a string with the address of the host in Tailscale, if connected **(optional)**
    - `hosts.<host_name>.interfaces.<interface>`: a map with the configuration of a network interface:
        - `network`: a string with the name of the network. `networks.<network>` must exist
        - `address`: a string with the address of this interface
        - `prefix_length`: a number with the length of the network prefix of the address

### Services

Contains the definition of the services under the homelab hosts:

- `services.<service_name>`:
    - `subdomain`: a string containing the subdomain used to connect to the service with Caddy, if possible **(optional)**
    - `host`: a string containing the host running the service. `hosts.<host>` must exist
    - `port`: a number containing the port at which the service listens for connections
    - `visibility`: a string describing whether the service is reachable only via VPN or not. If not configured, access is allowed via Internet. **(optional)**
