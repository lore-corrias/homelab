{ ... }:

{
  # Required for the one-time nixos-infect/NIXOS_LUSTRATE conversion.
  # NixOS 26.05 otherwise defaults to systemd stage 1.
  boot.initrd.systemd.enable = false;

  # OCI gives this VNIC its address via DHCP.
  networking.useDHCP = false;
  networking.interfaces.enp0s6.useDHCP = true;

  # Existing Ubuntu /boot partition.
  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/f4021678-bebc-4020-8842-f56474f33550";
    fsType = "ext4";
  };

  boot.kernelParams = [
    "console=tty0"
    "console=ttyAMA0,115200n8"
  ];

  # /boot is only ~768 MiB: the bootloader entries are limited by modules/cleanup.nix.
}
