import {
  to = proxmox_network_linux_bridge.homelab-bridge
  id = "${local.proxmox.node_name}:${local.proxmox.homelab_bridge}"
}

# The homelab bridge used to connect all devices. The segmentation of the network
# is handled by the switch at layer 2.
resource "proxmox_network_linux_bridge" "homelab-bridge" {
  node_name = local.proxmox.node_name
  name      = local.proxmox.homelab_bridge

  comment = "Bridge for internal Homelab devices"

  ports = local.proxmox.homelab_bridge_ports

  vlan_aware = true
  vids       = "2-4094"
}

import {
  to = proxmox_network_linux_bridge.wan-bridge
  id = "${local.proxmox.node_name}:${local.proxmox.wan_bridge}"
}

# The WAN bridge used to connect to the home LAN and the WAN in general.
# Devices connected to this bridge are NOT isolated from the home network.
resource "proxmox_network_linux_bridge" "wan-bridge" {
  node_name = local.proxmox.node_name
  name      = local.proxmox.wan_bridge

  address = "${local.lancelot_wan_interface.address}/${local.lancelot_wan_interface.prefix_length}"
  gateway = local.wan_network.gateway

  comment = "Bridge for the home LAN/WAN"

  ports = local.proxmox.wan_bridge_ports

  vlan_aware = false
}
