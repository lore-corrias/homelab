resource "proxmox_virtual_environment_vm" "nixos-caddy-vm" {
  name        = local.caddy.hostname
  description = "NixOS VM running the Caddy reverse proxy."
  tags        = ["lancelot", "caddy"]

  node_name = local.proxmox.node_name
  vm_id     = var.caddy-vm-id

  agent {
    enabled = !var.install-caddy-nixos
  }

  cpu {
    cores = var.caddy-vm-cores
    type  = "host"
  }

  memory {
    dedicated = var.caddy-vm-ram
    floating  = var.caddy-vm-ram
  }

  disk {
    datastore_id = var.proxmox-disks-pool-name
    interface    = "scsi0"
    size         = var.caddy-vm-disk-size
  }

  boot_order = var.install-caddy-nixos ? ["ide2", "scsi0"] : ["scsi0"]

  cdrom {
    interface = "ide2"
    file_id   = var.install-caddy-nixos ? proxmox_download_file.nixos-image.id : "none"
  }

  network_device {
    bridge  = local.proxmox.homelab_bridge
    vlan_id = local.caddy_network.vlan_id
  }

  operating_system {
    type = "l26"
  }

  serial_device {}

  tpm_state {
    version = "v2.0"
  }
}
