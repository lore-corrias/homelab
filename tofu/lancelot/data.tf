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
# One instance per TOML file; they are merged in locals.tf.
data "toml_file" "homelab_topology" {
  for_each = fileset(local.topology_dir, "*.toml")
  input    = file("${local.topology_dir}/${each.value}")
}
