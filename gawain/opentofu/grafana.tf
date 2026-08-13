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
