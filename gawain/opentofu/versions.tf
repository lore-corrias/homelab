terraform {
  required_version = ">= 1.12.0"

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "4.45.1"
    }
    sops = {
      source  = "carlpett/sops"
      version = "1.4.1"
    }
    toml = {
      source  = "tobotimus/toml"
      version = "0.3.0"
    }
  }
}
