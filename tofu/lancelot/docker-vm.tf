# Resource containing the ISO file of the NixOS image, validated
# with its SHA256 checksum.
resource "proxmox_download_file" "nixos-image" {
  content_type       = "iso"
  datastore_id       = var.proxmox-iso-pool-name
  node_name          = local.proxmox.node_name
  url                = var.nixos-iso-download
  checksum           = var.nixos-iso-checksum
  file_name          = var.nixos-iso-filename
  checksum_algorithm = "sha256"
  overwrite          = false
}

# Resource creating the actual VM with NixOS. The specifications of it
# are defined as variables
resource "proxmox_virtual_environment_vm" "nixos-docker-vm" {
  name        = local.nixos_docker.hostname
  description = "NixOS VM containing all Docker laboratories."
  tags        = ["lancelot", "docker"]

  node_name = local.proxmox.node_name
  vm_id     = var.nixos-vm-id

  agent {
    enabled = !var.install-nixos
  }

  cpu {
    cores = var.nixos-vm-cores
    type  = "host"
  }

  memory {
    dedicated = var.nixos-vm-ram
    floating  = var.nixos-vm-ram # docs specify it should be the same to enable ballooning
  }

  disk {
    datastore_id = var.proxmox-disks-pool-name
    interface    = "scsi0"
    size         = 32
  }

  boot_order = var.install-nixos ? ["ide2", "scsi0"] : ["scsi0"]

  cdrom {
    interface = "ide2"
    file_id   = var.install-nixos ? proxmox_download_file.nixos-image.id : "none"
  }

  network_device {
    bridge  = local.proxmox.homelab_bridge
    vlan_id = local.docker_network.vlan_id
  }

  operating_system {
    type = "l26"
  }

  serial_device {

  }

  tpm_state {
    version = "v2.0"
  }
}
