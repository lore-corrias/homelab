terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.111.1"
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

provider "sops" {}

provider "proxmox" {
  endpoint  = ephemeral.sops_file.proxmox_secrets.data["PM_API_URL"]
  api_token = "${ephemeral.sops_file.proxmox_secrets.data["PM_API_TOKEN_ID"]}=${ephemeral.sops_file.proxmox_secrets.data["PM_API_TOKEN_SECRET"]}"
  insecure  = true

  ssh {
    agent    = true
    username = "terraform"

    node {
      name    = local.proxmox.node_name
      address = ephemeral.sops_file.proxmox_secrets.data["PM_ADDRESS"]
    }
  }
}
