locals {
  topology        = data.toml_file.homelab_topology.content
  grafana_service = local.topology.services.grafana
  grafana_url     = "https://${local.grafana_service.subdomain}.${local.topology.site.base_domain}"
}

# Authentication using SOPS
provider "grafana" {
  url                    = local.grafana_url
  auth                   = ephemeral.sops_file.grafana_secrets.data["grafana.auth_url"]
  store_dashboard_sha256 = true
}

provider "sops" {}
