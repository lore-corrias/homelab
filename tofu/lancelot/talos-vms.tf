# Resource containing the Disk image of Talos
resource "proxmox_download_file" "talos-disk-image" {
  decompression_algorithm = "zst"
  content_type            = "iso"
  datastore_id            = var.proxmox-iso-pool-name
  node_name               = local.proxmox.node_name
  url                     = var.talos-disk-image-url
  file_name               = var.talos-disk-filename
  checksum                = var.talos-disk-image-checksum
  checksum_algorithm      = "sha256"
  overwrite               = false

  lifecycle {
    enabled = var.download-images
  }
}

# Resource creating the k8s controller with Talos
resource "proxmox_virtual_environment_vm" "talos-controller-vm" {
  name        = local.kubernetes.configs.controller_hostname
  description = "Talos controller VM, part of the Kubernetes cluster."
  tags        = ["talos", "controller", "kubernetes"]

  node_name = local.proxmox.node_name
  vm_id     = var.talos-worker-vm-base-id

  machine = "q35"
  bios    = "ovmf"

  efi_disk {
    datastore_id      = var.proxmox-disks-pool-name
    type              = "4m"
    pre_enrolled_keys = false
  }

  agent {
    enabled = true
  }

  cpu {
    cores = local.kubernetes.controller.cpu_cores
    type  = "host"
  }

  memory {
    dedicated = local.kubernetes.controller.memory_size
    # floating == dedicated adds the virtio balloon device (so free page
    # reporting can return memory the guest frees to the host) without letting
    # Proxmox shrink the VM below what the kubelet saw at boot.
    floating = local.kubernetes.controller.memory_size
  }

  disk {
    file_id     = try(proxmox_download_file.talos-disk-image.id, "${var.proxmox-iso-pool-name}:iso/${var.talos-disk-filename}")
    interface   = "scsi0"
    file_format = "raw"
    discard     = "on"
    size        = local.kubernetes.controller.disk_size
  }

  boot_order = ["scsi0"]

  network_device {
    bridge      = local.proxmox.homelab_bridge
    vlan_id     = local.docker_network.vlan_id
    mac_address = var.talos-controller-vm-mac-address
  }

  operating_system {
    type = "l26"
  }

  serial_device {

  }

  tpm_state {
    datastore_id = var.proxmox-disks-pool-name
    version      = "v2.0"
  }

  # The image only seeds the disk at creation (tuppr handles upgrades), so a
  # re-downloaded image must not replace the VM.
  lifecycle {
    ignore_changes = [disk[0].file_id]
  }
}

# Resource creating the k8s workers with Talos
resource "proxmox_virtual_environment_vm" "talos-worker-vm" {
  for_each    = toset(local.kubernetes.configs.workers)
  name        = "${local.kubernetes.configs.base_worker_hostname}${each.key}"
  description = "Talos worker VM ${each.key}, part of the Kubernetes cluster."
  tags        = ["talos", "kubernetes"]

  node_name = local.proxmox.node_name
  vm_id     = var.talos-worker-vm-base-id + local.kubernetes.workers["${each.value}"]["worker_index"]

  machine = "q35"
  bios    = "ovmf"

  efi_disk {
    datastore_id      = var.proxmox-disks-pool-name
    type              = "4m"
    pre_enrolled_keys = false
  }

  agent {
    enabled = true
  }

  cpu {
    cores = local.kubernetes.workers["${each.key}"].cpu_cores
    type  = "host"
  }

  memory {
    dedicated = local.kubernetes.workers["${each.key}"].memory_size
    # See the controller VM above for why floating == dedicated.
    floating = local.kubernetes.workers["${each.key}"].memory_size
  }

  disk {
    file_id     = try(proxmox_download_file.talos-disk-image.id, "${var.proxmox-iso-pool-name}:iso/${var.talos-disk-filename}")
    interface   = "scsi0"
    file_format = "raw"
    iothread    = true
    discard     = "on"
    size        = local.kubernetes.workers["${each.key}"].disk_size
  }

  boot_order = ["scsi0"]

  network_device {
    bridge      = local.proxmox.homelab_bridge
    vlan_id     = local.docker_network.vlan_id
    mac_address = var.talos-worker-vm-mac-addresses[each.key]
  }

  operating_system {
    type = "l26"
  }

  serial_device {

  }

  tpm_state {
    datastore_id = var.proxmox-disks-pool-name
    version      = "v2.0"
  }

  # See the controller VM above.
  lifecycle {
    ignore_changes = [disk[0].file_id]
  }
}
