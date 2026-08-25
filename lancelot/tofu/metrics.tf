resource "proxmox_metrics_server" "influxdb_server" {
  name            = "grafana_influxdb"
  server          = local.topology.services.grafana.vpn_ip
  influx_bucket   = "proxmox"
  influx_db_proto = "http"
  port            = 8086
  type            = "influxdb"
}
