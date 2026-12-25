## Shared topology
variable "topology_dir" {
  type        = string
  description = "Optional path to the shared homelab topology directory of TOML files."
  default     = null
  nullable    = true
}

## Proxmox Variables
variable "proxmox-disks-pool-name" {
  type        = string
  description = "The name of the Proxmox data pool to store VMs disks."
  default     = "local-lvm"
}

variable "proxmox-iso-pool-name" {
  type        = string
  description = "The name of the Proxmox data pool to store ISO images."
  default     = "local"
}

## pfSense variables
variable "pfsense-iso-filename" {
  type        = string
  description = "The name of the ISO file to be saved containing the pfSense image."
  default     = "pfsense.iso"
}

variable "pfsense-iso-download" {
  type        = string
  description = "The URL used to download the pfSense ISO image. Must be gz-compressed."
}

variable "pfsense-iso-checksum" {
  type        = string
  description = "The URL used to verify the SHA256 of the downloaded ISO."
}

variable "pfsense-vm-ram" {
  type        = number
  description = "Size of the RAM to be allocated to the pfSense VM, in bytes."
}

variable "pfsense-vm-cores" {
  type        = number
  description = "Number of CPU cores allocated to the pfSense VM."
}

variable "pfsense-vm-id" {
  type        = string
  description = "ID of the pfSense VM."
}

variable "install-pfsense" {
  type        = bool
  description = "Boot the pfSense installer ISO rather than the installed VM disk."
  default     = false
}

## NixOS Variables
variable "install-nixos" {
  type        = bool
  description = "Boot the NixOS installer ISO rather than the installed VM disk."
  default     = false
}

variable "nixos-iso-filename" {
  type        = string
  description = "The name of the ISO file to be saved containing the NixOS image."
  default     = "nixos.img"
}

variable "nixos-iso-download" {
  type        = string
  description = "The URL used to download the NixOS ISO image."
}

variable "nixos-iso-checksum" {
  type        = string
  description = "The URL used to verify the SHA256 of the downloaded ISO."
}

variable "nixos-vm-ram" {
  type        = number
  description = "Size of the RAM to be allocated to the NixOS VM, in bytes."
}

variable "nixos-vm-cores" {
  type        = number
  description = "Number of CPU cores allocated to the NixOS VM."
}

variable "nixos-vm-id" {
  type        = string
  description = "ID of the NixOS VM."
}

## Bastion container

variable "bastion-vm-disk-download" {
  type        = string
  description = "The URL to download the qcow disk of the bastion VM."
}

variable "bastion-vm-disk-checksum" {
  type        = string
  description = "The SHA512 checksum of the qcow disk of the bastion VM."
}

variable "bastion-vm-ram" {
  type        = number
  description = "Size of the RAM of the bastion VM, in bytes."
}

variable "bastion-vm-cores" {
  type        = number
  description = "Number of CPU cores of the bastion VM."
}

variable "bastion-vm-id" {
  type        = number
  description = "ID of the bastion VM."
}

variable "bastion-disk-size" {
  type        = number
  description = "Size of the disk of the bsation VM."
}

variable "bastion-ssh-pubkey" {
  type        = string
  description = "Public key to access the bastion container via SSH."
}

variable "bastion-vm-filename" {
  type        = string
  description = "The filename of the saved disk for the bastion VM."
}

## Caddy VM
variable "install-caddy-nixos" {
  type        = bool
  description = "Boot the NixOS installer ISO rather than the installed Caddy VM disk."
  default     = false
}

variable "caddy-vm-ram" {
  type        = number
  description = "RAM allocated to the Caddy VM in MiB."
}

variable "caddy-vm-cores" {
  type        = number
  description = "Number of CPU cores allocated to the Caddy VM."
}

variable "caddy-vm-id" {
  type        = number
  description = "Proxmox VM ID assigned to the Caddy VM."
}

variable "caddy-vm-disk-size" {
  type        = number
  description = "Disk size of the Caddy VM in GiB."
}

## Forgejo runner LXC
variable "forgejo-runner-lxc-template-filename" {
  type        = string
  description = "Filename used for the downloaded NixOS LXC template."
}

variable "forgejo-runner-lxc-template-download" {
  type        = string
  description = "URL of the pinned NixOS Proxmox LXC template."
}

variable "forgejo-runner-lxc-template-checksum" {
  type        = string
  description = "SHA256 checksum of the NixOS LXC template."
}

variable "forgejo-runner-lxc-ram" {
  type        = number
  description = "RAM allocated to the Forgejo runner LXC in MiB."
}

variable "forgejo-runner-lxc-cores" {
  type        = number
  description = "Number of CPU cores allocated to the Forgejo runner LXC."
}

variable "forgejo-runner-lxc-id" {
  type        = number
  description = "Proxmox VM ID assigned to the Forgejo runner LXC."
}

variable "forgejo-runner-lxc-disk-size" {
  type        = number
  description = "Root filesystem size of the Forgejo runner LXC in GiB."
}

variable "forgejo-runner-lxc-ssh-pubkey" {
  type        = string
  description = "SSH public key authorized for the Forgejo runner LXC root account."
}

## Talos VMs

variable "talos-worker-vm-base-id" {
  type        = number
  description = "Base of the k8s workers' VM id. Any worker node will be <base> + <n_node> + 1. Will be the ID of the controller VM."
}

variable "talos-controller-vm-mac-address" {
  type        = string
  description = "Stable MAC address assigned to the Talos controller VM network device."
}

variable "talos-worker-vm-mac-addresses" {
  type        = map(string)
  description = "Stable MAC addresses assigned to Talos worker VM network devices, keyed by worker name."
}

variable "talos-disk-image-url" {
  type        = string
  description = "URL to the image of the disk, XZ-compressed."
}

variable "talos-disk-filename" {
  type        = string
  description = "Name of the file where the disk image is saved."
}

variable "talos-disk-image-checksum" {
  type        = string
  description = "SHA256 checksum of the Talos disk image."
}

## Headscale LXC
variable "headscale-lxc-template-filename" {
  type        = string
  description = "Filename used for the downloaded NixOS LXC template."
}

variable "headscale-lxc-template-download" {
  type        = string
  description = "URL of the pinned NixOS Proxmox LXC template."
}

variable "headscale-lxc-template-checksum" {
  type        = string
  description = "SHA256 checksum of the NixOS LXC template."
}

variable "headscale-lxc-ram" {
  type        = number
  description = "RAM allocated to the Headscale LXC in MiB."
}

variable "headscale-lxc-cores" {
  type        = number
  description = "Number of CPU cores allocated to the Headscale LXC."
}

variable "headscale-lxc-id" {
  type        = number
  description = "Proxmox VM ID assigned to the Headscale LXC."
}

variable "headscale-lxc-disk-size" {
  type        = number
  description = "Root filesystem size of the Headscale LXC in GiB."
}

variable "headscale-lxc-ssh-pubkey" {
  type        = string
  description = "SSH public key authorized for the Headscale LXC root account."
}

## Ollama VM

variable "llm-vm-ram" {
  type        = number
  description = "Size of the RAM to be allocated to the Ollama VM, in bytes."
}

variable "llm-vm-cores" {
  type        = number
  description = "Number of CPU cores allocated to the Ollama VM."
}

variable "llm-vm-id" {
  type        = string
  description = "ID of the Ollama VM."
}

variable "install-llm-vm-nixos" {
  type        = bool
  description = "Boot the NixOS installer ISO rather than the installed Ollama VM disk."
  default     = false
}

variable "download-images" {
  type        = bool
  description = "Manage the Talos, NixOS and bastion images. Enable to create or rebuild a VM that needs one; disabling deletes images that still exist."
  default     = false
}
