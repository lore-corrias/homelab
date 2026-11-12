locals {
  topology_dir = coalesce(var.topology_dir, "${path.module}/../../homelab-topology")

  # Every topology file owns distinct top-level keys, so a shallow merge is
  # enough. Overlaps are rejected by the NixOS flake evaluation in CI.
  topology = merge([for file in data.toml_file.homelab_topology : file.content]...)

  proxmox            = local.topology.proxmox
  networks           = local.topology.networks
  hosts              = local.topology.hosts
  docker_network     = local.networks.vlan10
  caddy_network      = local.networks.vlan30
  llm_network        = local.networks.vlan40
  management_network = local.networks.vlan99
  wan_network        = local.networks.wan

  kubernetes = local.topology.kubernetes

  lancelot_wan_interface = local.hosts.lancelot.interfaces.eth0

  docker_vm = local.hosts["docker-vm"]

  llm_vm = local.hosts["llm_vm"]

  caddy = local.hosts.caddy

  forgejo_runner           = local.hosts["forgejo-runner"]
  forgejo_runner_interface = local.forgejo_runner.interfaces[local.forgejo_runner.primary_interface]

  headscale           = local.hosts.headscale
  headscale_interface = local.headscale.interfaces[local.headscale.primary_interface]

  bastion           = local.hosts.bastion
  bastion_interface = local.bastion.interfaces[local.bastion.primary_interface]
}
