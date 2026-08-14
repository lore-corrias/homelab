locals {
  dashboards = {
    pfsense             = jsondecode(file("${path.module}/dashboards/pfsense.json"))
    proxmox             = jsondecode(file("${path.module}/dashboards/proxmox.json"))
    forgejo             = jsondecode(file("${path.module}/dashboards/forgejo.json"))
    tailscale           = jsondecode(file("${path.module}/dashboards/tailscale.json"))
    nodes               = jsondecode(file("${path.module}/dashboards/nodes.json"))
    zfs-dataset-details = jsondecode(file("${path.module}/dashboards/zfs-dataset-details.json"))
    zfs-datasets        = jsondecode(file("${path.module}/dashboards/zfs-datasets.json"))
  }
}

resource "grafana_apps_dashboard_dashboard_v2" "pfsense" {
  metadata {
    uid        = local.dashboards.pfsense.metadata.uid
    folder_uid = grafana_folder.lancelot.uid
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
    uid        = local.dashboards.proxmox.metadata.uid
    folder_uid = grafana_folder.lancelot.uid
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
    uid        = local.dashboards.forgejo.metadata.uid
    folder_uid = grafana_folder.zero.uid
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
    uid        = local.dashboards.tailscale.metadata.uid
    folder_uid = grafana_folder.lancelot.uid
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

resource "grafana_apps_dashboard_dashboard_v2" "nodes" {
  metadata {
    uid        = local.dashboards.nodes.metadata.uid
    folder_uid = grafana_folder.infrastructure.uid
  }

  spec {
    title = local.dashboards.nodes.spec.title
    json  = jsonencode(local.dashboards.nodes.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}

resource "grafana_apps_dashboard_dashboard_v2" "zfs-dataset-details" {
  metadata {
    uid        = local.dashboards.zfs-dataset-details.metadata.uid
    folder_uid = grafana_folder.zfs.uid
  }

  spec {
    title = local.dashboards.zfs-dataset-details.spec.title
    json  = jsonencode(local.dashboards.zfs-dataset-details.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}

resource "grafana_apps_dashboard_dashboard_v2" "zfs-datasets" {
  metadata {
    uid        = local.dashboards.zfs-datasets.metadata.uid
    folder_uid = grafana_folder.zfs.uid
  }

  spec {
    title = local.dashboards.zfs-datasets.spec.title
    json  = jsonencode(local.dashboards.zfs-datasets.spec)
  }

  options {
    manager_identity = "gawain-opentofu"
    overwrite        = true
  }
}
