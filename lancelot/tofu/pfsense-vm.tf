import {
  to = proxmox_download_file.pfsense-image
  id = "${local.proxmox.node_name}/${var.proxmox-iso-pool-name}:iso/${var.pfsense-iso-filename}"
}

# Resource containing the ISO file of the pfSense image, validated
# with its SHA256 checksum.
resource "proxmox_download_file" "pfsense-image" {
  content_type            = "iso"
  datastore_id            = var.proxmox-iso-pool-name
  file_name               = var.pfsense-iso-filename
  node_name               = local.proxmox.node_name
  url                     = var.pfsense-iso-download
  checksum                = var.pfsense-iso-checksum
  checksum_algorithm      = "sha256"
  decompression_algorithm = "gz"
  overwrite               = false
}

import {
  to = proxmox_virtual_environment_vm.pfsense-vm
  id = "${local.proxmox.node_name}/${var.pfsense-vm-id}"
}

# Resource creating the actual VM with pfSense. The specifications of it
# are defined as variables
resource "proxmox_virtual_environment_vm" "pfsense-vm" {
  name        = local.hosts.router.hostname
  description = "pfSense VM routing traffic for the homelab."
  tags        = ["lancelot"]

  node_name = local.proxmox.node_name
  vm_id     = var.pfsense-vm-id

  agent {
    enabled = true
  }

  cpu {
    cores = var.pfsense-vm-cores
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = var.pfsense-vm-ram
  }

  disk {
    datastore_id = var.proxmox-disks-pool-name
    interface    = "virtio0"
    size         = 32
    iothread     = true
  }

  dynamic "cdrom" {
    for_each = var.install-pfsense ? [proxmox_download_file.pfsense-image.id] : []

    content {
      interface = "ide2"
      file_id   = cdrom.value
    }
  }

  boot_order = var.install-pfsense ? ["virtio0"] : ["virtio0", "ide2", "net0"]

  network_device {
    bridge = local.proxmox.wan_bridge
  }

  network_device {
    bridge = local.proxmox.homelab_bridge
  }

  scsi_hardware = "virtio-scsi-single"

  operating_system {
    type = "l26"
  }

  on_boot = true
}
