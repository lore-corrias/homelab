# Download the pinned NixOS LXC template used by the Forgejo runner's container.
resource "proxmox_download_file" "forgejo_runner_lxc_template" {
  content_type = "vztmpl"
  datastore_id = var.proxmox-iso-pool-name
  node_name    = local.proxmox.node_name

  url       = var.forgejo-runner-lxc-template-download
  file_name = var.forgejo-runner-lxc-template-filename

  checksum           = var.forgejo-runner-lxc-template-checksum
  checksum_algorithm = "sha256"

  overwrite           = false
  overwrite_unmanaged = false
}

resource "proxmox_virtual_environment_container" "forgejo_runner_lxc" {
  description = "NixOS LXC running the Forgejo runner."
  tags        = ["lancelot", "forgejo", "git"]

  node_name = local.proxmox.node_name
  vm_id     = var.forgejo-runner-lxc-id

  started       = true
  start_on_boot = true
  unprivileged  = true

  features {
    nesting = true
  }

  cpu {
    cores = var.forgejo-runner-lxc-cores
  }

  memory {
    dedicated = var.forgejo-runner-lxc-ram
    swap      = 0
  }

  disk {
    datastore_id = var.proxmox-disks-pool-name
    size         = var.forgejo-runner-lxc-disk-size
  }

  initialization {
    hostname = local.forgejo_runner.hostname

    ip_config {
      ipv4 {
        address = "${local.forgejo_runner_interface.address}/${local.forgejo_runner_interface.prefix_length}"
        gateway = local.docker_network.gateway
      }
    }

    dns {
      servers = local.docker_network.dns_servers
    }

    user_account {
      keys = [trimspace(var.forgejo-runner-lxc-ssh-pubkey)]
    }
  }

  network_interface {
    name    = "veth0"
    bridge  = local.proxmox.homelab_bridge
    vlan_id = local.docker_network.vlan_id
  }

  operating_system {
    template_file_id = proxmox_download_file.forgejo_runner_lxc_template.id
    type             = "nixos"
  }

  wait_for_ip {
    ipv4 = true
  }

  device_passthrough {
    path       = "/dev/net/tun"
    mode       = "0660"
    uid        = 0
    gid        = 0
    deny_write = false
  }
}
