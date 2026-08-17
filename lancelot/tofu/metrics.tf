resource "proxmox_metrics_server" "influxdb_server" {
  name   = "grafana_influxdb"
  server = local.topology.services.grafana.vpn_ip
  port   = 8089
  type   = "influxdb"
}
