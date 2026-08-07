# Sops file containing all the credentials. Must be
# encrypted before running OpenTofu.
ephemeral "sops_file" "proxmox_secrets" {
  source_file = ".env"
}
# Sops file containing all the credentials. Must be
# encrypted before running OpenTofu. For values
# which cannot be placed in ephemeral blocks
data "sops_file" "proxmox_persistent_secrets" {
  source_file = ".env"
}

# Shared, non-secret topology consumed by Tofu and the host configurations.
data "toml_file" "homelab_topology" {
  input = file(coalesce(
    var.topology_file,
    "${path.module}/../../homelab-topology/topology.toml",
  ))
}
