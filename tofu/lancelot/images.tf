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

  lifecycle {
    enabled = var.download-images
  }
}
