resource "grafana_folder" "lancelot" {
  title = "Lancelot"
}

resource "grafana_folder" "zero" {
  title = "Zero"
}

resource "grafana_folder" "infrastructure" {
  title = "Infrastructure"
}

resource "grafana_folder" "zfs" {
  title             = "ZFS"
  parent_folder_uid = grafana_folder.infrastructure.uid
}
