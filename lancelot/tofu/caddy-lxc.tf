# Download the pinned NixOS LXC template used by the Caddy container.
resource "proxmox_download_file" "caddy_lxc_template" {
  content_type = "vztmpl"
  datastore_id = var.proxmox-iso-pool-name
  node_name    = local.proxmox.node_name

  url       = var.caddy-lxc-template-download
  file_name = var.caddy-lxc-template-filename

  checksum           = var.caddy-lxc-template-checksum
  checksum_algorithm = "sha256"

  overwrite           = false
  overwrite_unmanaged = false
}

resource "proxmox_virtual_environment_container" "caddy_lxc" {
  description = "NixOS LXC running the Caddy reverse proxy."
  tags        = ["lancelot", "caddy"]

  node_name = local.proxmox.node_name
  vm_id     = var.caddy-lxc-id

  started       = true
  start_on_boot = true
  unprivileged  = true

  features {
    nesting = true
  }

  cpu {
    cores = var.caddy-lxc-cores
  }

  memory {
    dedicated = var.caddy-lxc-ram
    swap      = 0
  }

  disk {
    datastore_id = var.proxmox-disks-pool-name
    size         = var.caddy-lxc-disk-size
  }

  initialization {
    hostname = local.caddy.hostname

    ip_config {
      ipv4 {
        address = "${local.caddy_interface.address}/${local.caddy_interface.prefix_length}"
        gateway = local.caddy_network.gateway
      }
    }

    dns {
      servers = local.caddy_network.dns_servers
    }

    user_account {
      keys = [trimspace(var.caddy-lxc-ssh-pubkey)]
    }
  }

  network_interface {
    name    = "veth0"
    bridge  = local.proxmox.homelab_bridge
    vlan_id = local.caddy_network.vlan_id
  }

  operating_system {
    template_file_id = proxmox_download_file.caddy_lxc_template.id
    type             = "nixos"
  }

  wait_for_ip {
    ipv4 = true
  }
}
