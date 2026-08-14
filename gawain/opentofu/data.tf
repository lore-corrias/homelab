# Shared, non-secret topology consumed by infrastructure and service configuration.
data "toml_file" "homelab_topology" {
  input = file(coalesce(
    var.topology_file,
    "${path.module}/../../homelab-topology/topology.toml",
  ))
}

# Sops file containing all the credentials. Must be
# encrypted before running OpenTofu.
ephemeral "sops_file" "grafana_secrets" {
  source_file = "secrets/grafana.yaml"
}

data "sops_file" "grafana_secrets" {
  source_file = "secrets/grafana.yaml"
}
