locals {
  dashboards = {
    pfsense   = jsondecode(file("${path.module}/dashboards/pfsense.json"))
    proxmox   = jsondecode(file("${path.module}/dashboards/proxmox.json"))
    forgejo   = jsondecode(file("${path.module}/dashboards/forgejo.json"))
    tailscale = jsondecode(file("${path.module}/dashboards/tailscale.json"))
  }
}

# This datasource keeps its existing UID because both dashboard definitions
# refer to it. The import block adopts the object provisioned by Ansible.
resource "grafana_data_source" "prometheus" {
  uid               = "prometheus"
  name              = "Prometheus"
  type              = "prometheus"
  access_mode       = "proxy"
  url               = "http://127.0.0.1:9090"
  is_default        = true
  json_data_encoded = jsonencode({ timeInterval = "30s" })
}

resource "grafana_apps_dashboard_dashboard_v2" "pfsense" {
  metadata {
    uid = local.dashboards.pfsense.metadata.uid
  }

  spec {
    title = local.dashboards.pfsense.spec.title
    json  = jsonencode(local.dashboards.pfsense.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}

resource "grafana_apps_dashboard_dashboard_v2" "proxmox" {
  metadata {
    uid = local.dashboards.proxmox.metadata.uid
  }

  spec {
    title = local.dashboards.proxmox.spec.title
    json  = jsonencode(local.dashboards.proxmox.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}

resource "grafana_apps_dashboard_dashboard_v2" "forgejo" {
  metadata {
    uid = local.dashboards.forgejo.metadata.uid
  }

  spec {
    title = local.dashboards.forgejo.spec.title
    json  = jsonencode(local.dashboards.forgejo.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}

resource "grafana_apps_dashboard_dashboard_v2" "tailscale" {
  metadata {
    uid = local.dashboards.tailscale.metadata.uid
  }

  spec {
    title = local.dashboards.tailscale.spec.title
    json  = jsonencode(local.dashboards.tailscale.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}
