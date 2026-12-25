resource "proxmox_download_file" "bastion_vm_disk" {
  content_type = "import"

  datastore_id = var.proxmox-iso-pool-name
  node_name    = local.proxmox.node_name

  url = var.bastion-vm-disk-download

  file_name = var.bastion-vm-filename

  checksum           = var.bastion-vm-disk-checksum
  checksum_algorithm = "sha512"

  overwrite           = false
  overwrite_unmanaged = false

  lifecycle {
    enabled = var.download-images
  }
}

resource "proxmox_virtual_environment_file" "bastion_cloud_init" {
  content_type = "snippets"
  datastore_id = var.proxmox-iso-pool-name
  node_name    = local.proxmox.node_name

  source_raw {
    file_name = "bastion-cloud-init.yaml"

    data = templatefile("./templates/bastion-cloud-init.yml.tftpl", {
      hostname           = local.bastion.hostname,
      ssh_pubkey         = var.bastion-ssh-pubkey,
      root_password_hash = data.sops_file.proxmox_persistent_secrets.data["BASTION_ROOT_PASSWORD_HASH"]
    })
  }
}

resource "proxmox_virtual_environment_vm" "bastion_vm" {
  name        = local.bastion.hostname
  description = "Bastion VM used to manage homelab VLANs."

  node_name = local.proxmox.node_name
  vm_id     = var.bastion-vm-id

  started         = true
  on_boot         = true
  stop_on_destroy = true

  operating_system {
    type = "l26"
  }

  cpu {
    cores = var.bastion-vm-cores
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = var.bastion-vm-ram
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = var.proxmox-disks-pool-name
    import_from  = try(proxmox_download_file.bastion_vm_disk.id, "${var.proxmox-iso-pool-name}:import/${var.bastion-vm-filename}")

    interface = "scsi0"
    size      = var.bastion-disk-size

    iothread = true
    discard  = "on"
    ssd      = true
  }

  initialization {
    datastore_id = var.proxmox-disks-pool-name

    ip_config {
      ipv4 {
        address = "${local.bastion_interface.address}/${local.bastion_interface.prefix_length}"
        gateway = local.management_network.gateway
      }
    }

    dns {
      servers = local.management_network.dns_servers
    }

    user_data_file_id = proxmox_virtual_environment_file.bastion_cloud_init.id
  }

  network_device {
    bridge  = local.proxmox.homelab_bridge
    vlan_id = local.management_network.vlan_id
    model   = "virtio"
  }

  agent {
    enabled = true
    trim    = true

    wait_for_ip {
      ipv4 = true
    }
  }

  boot_order = ["scsi0"]

  # Provides a useful Proxmox serial console for cloud images.
  serial_device {}

  # The image only seeds the disk at creation, so a re-downloaded image must
  # not touch the existing VM.
  lifecycle {
    ignore_changes = [disk[0].import_from]
  }
}
