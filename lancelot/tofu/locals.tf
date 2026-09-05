locals {
  topology = data.toml_file.homelab_topology.content

  proxmox            = local.topology.proxmox
  networks           = local.topology.networks
  hosts              = local.topology.hosts
  docker_network     = local.networks.vlan10
  caddy_network      = local.networks.vlan30
  management_network = local.networks.vlan99
  wan_network        = local.networks.wan

  kubernetes = local.topology.kubernetes

  lancelot_wan_interface = local.hosts.lancelot.interfaces.eth0

  nixos_docker = local.hosts.dockervm

  caddy = local.hosts.nixos_caddy

  forgejo_runner           = local.hosts.nixos_forgejo_runner
  forgejo_runner_interface = local.forgejo_runner.interfaces[local.forgejo_runner.primary_interface]

  headscale           = local.hosts.nixos_headscale
  headscale_interface = local.headscale.interfaces[local.headscale.primary_interface]

  bastion           = local.hosts.bastion
  bastion_interface = local.bastion.interfaces[local.bastion.primary_interface]
}
