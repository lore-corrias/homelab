# Named mapping for the RTX 4050, so the VM can reference it without root@pam.
resource "proxmox_hardware_mapping_pci" "rtx4050" {
  name    = "rtx4050"
  comment = "Laptop RTX 4050 for LLM inference"

  map = [{
    node         = local.proxmox.node_name
    path         = "0000:01:00"
    id           = "10de:28e1"
    subsystem_id = "17aa:3e53"
    iommu_group  = 17
  }]
}

resource "proxmox_virtual_environment_vm" "nixos-llm-vm" {
  name        = local.llm_vm.hostname
  description = "NixOS VM running Ollama with RTX 4050 passthrough."
  tags        = ["lancelot", "llm", "gpu"]

  node_name = local.proxmox.node_name
  vm_id     = var.llm-vm-id

  machine = "q35"
  bios    = "ovmf"
  on_boot = true

  agent {
    enabled = !var.install-llm-vm-nixos
  }

  cpu {
    cores = var.llm-vm-cores # 4–6
    type  = "host"
  }

  memory {
    dedicated = var.llm-vm-ram # 6144
    floating  = 0              # disables ballooning; RAM is pinned by passthrough anyway
  }

  efi_disk {
    datastore_id      = var.proxmox-disks-pool-name
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = false # no Secure Boot keys, so the NixOS ISO boots
  }

  disk {
    datastore_id = var.proxmox-disks-pool-name
    interface    = "scsi0"
    size         = 60 # Nix store + models
  }

  hostpci {
    device  = "hostpci0"
    mapping = proxmox_hardware_mapping_pci.rtx4050.name
    pcie    = true
    rombar  = true
    xvga    = false # compute only; console stays on the virtual display
  }

  boot_order = var.install-llm-vm-nixos ? ["ide2", "scsi0"] : ["scsi0"]

  cdrom {
    interface = "ide2"
    file_id   = var.install-llm-vm-nixos ? try(proxmox_download_file.nixos-image.id, "${var.proxmox-iso-pool-name}:iso/${var.nixos-iso-filename}") : "none"
  }

  network_device {
    bridge  = local.proxmox.homelab_bridge
    vlan_id = local.llm_network.vlan_id
  }

  operating_system {
    type = "l26"
  }

  serial_device {}

  tpm_state {
    datastore_id = var.proxmox-disks-pool-name
    version      = "v2.0"
  }
}
