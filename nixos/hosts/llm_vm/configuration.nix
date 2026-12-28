# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{
  config,
  pkgs,
  homelabTopology,
  topologyHelpers,
  ...
}:

let
  llmHost = homelabTopology.hosts.llm_vm;
  dynamicNetworks = topologyHelpers.getSystemdHostInterfaces llmHost.interfaces;
in
{
  imports = [
    ./hardware-configuration.nix
    ./ollama.nix
    ./librechat.nix
    ./litellm.nix
    ./whisper.nix
    ./disk-config.nix
    ./sops.nix
  ];

  # UEFI boot (OVMF): systemd-boot installs into the ESP mounted at /boot.
  # EFI variables persist in the VM's efi_disk, so they can be written.
  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  # Open ports in the firewall.
  networking = {
    hostName = homelabTopology.hosts.llm_vm.hostname;
    domain = "";

    useDHCP = false;
    useNetworkd = true;

    firewall = {
      enable = true;

      interfaces."tailscale0".allowedTCPPorts = [
        # Allow SSH connections via Tailscale
        22
        # Allow node and GPU exporter connections via Tailscale
        homelabTopology.monitoring.targets.llm-vm-node.port
        homelabTopology.monitoring.targets.llm-vm-gpu.port
      ];

      # LibreChat and LiteLLM, reached by Caddy through pfSense
      interfaces.${llmHost.primary_interface}.allowedTCPPorts = [
        homelabTopology.services.chat.port
        homelabTopology.services.llm.port
      ];
    };
    # networking.firewall.allowedUDPPorts = [ ... ];
    # Or disable the firewall altogether.
  };

  # Use networkd to manage networks
  # Configure a static address under VLAN `10`
  systemd.network = {
    enable = true;
    networks = dynamicNetworks;
  };

  system.stateVersion = "26.05";

  # Enable qemu-guest-agent to let Proxmox query the state of the VM
  services.qemuGuest.enable = true;

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  time.timeZone = homelabTopology.site.time_zone;

  # Enable SSH disabling password and root authentication
  services.openssh = {
    enable = true;
    # Only reachable through tailscale0, opened above
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "yes";
    };
  };

  users.users = {
    # Add root key to redeploy the image
    root.openssh.authorizedKeys.keys = [
      homelabTopology.ssh.public_key
    ];
  };

  security.sudo.wheelNeedsPassword = true;

  # Install some utilities
  environment.systemPackages = with pkgs; [
    git
    vim
    curl
  ];

  # Allow remote updates with flakes and non-root users
  nix.settings = {
    trusted-users = [
      "root"
      "@wheel"
    ];
    experimental-features = [
      "nix-command"
      "flakes"
    ];
  };

  # Nvidia configuration
  nixpkgs.config.allowUnfree = true;
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
    nvidiaSettings = false;
    # Keep the GPU initialised while no program uses it, so each model load
    # skips reinitialising the driver. Costs a few watts: the GPU never powers off
    nvidiaPersistenced = true;
    # Follows nixpkgs, so a flake lock bump can change the driver. Userspace
    # refuses to talk to a loaded kernel module of another version, so the GPU
    # stops working until a reboot: rebootIfStale below handles it
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };

  # GPU usage, VRAM, temperature and power, read through nvidia-smi
  services.prometheus.exporters.nvidia-gpu = {
    enable = true;
    port = homelabTopology.monitoring.targets.llm-vm-gpu.port;
  };

  # Reboot the host after a deploy bumped the nvidia drivers' versions
  homelab.rebootIfStale.enable = true;
}
