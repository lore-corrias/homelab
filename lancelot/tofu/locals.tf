locals {
  topology = data.toml_file.homelab_topology.content

  proxmox            = local.topology.proxmox
  networks           = local.topology.networks
  hosts              = local.topology.hosts
  docker_network     = local.networks.docker
  caddy_network      = local.networks.caddy
  management_network = local.networks.management
  wan_network        = local.networks.wan

  lancelot_wan_interface = local.hosts.lancelot.interfaces.wan

  nixos_docker = local.hosts.nixos_docker

  caddy           = local.hosts.nixos_caddy
  caddy_interface = local.caddy.interfaces[local.caddy.primary_interface]

  forgejo_runner           = local.hosts.nixos_forgejo_runner
  forgejo_runner_interface = local.forgejo_runner.interfaces[local.forgejo_runner.primary_interface]

  headscale           = local.hosts.nixos_headscale
  headscale_interface = local.headscale.interfaces[local.headscale.primary_interface]

  bastion           = local.hosts.bastion
  bastion_interface = local.bastion.interfaces[local.bastion.primary_interface]
}
