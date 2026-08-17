# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{
  lib,
  pkgs,
  homelabTopology,
  ...
}:

let
  dockerHost = homelabTopology.hosts.nixos_docker;
  dockerInterface = dockerHost.interfaces.${dockerHost.primary_interface};
  dockerNetwork = homelabTopology.networks.${dockerInterface.network};
in
{
  imports = [
    ./hardware-configuration.nix
    ./komodo.nix
    ./sops.nix
    ./tailscale.nix
  ];

  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "26.05"; # Did you read the comment?

  # Specify that the GRUB partition is under /dev/sda
  boot.loader = {
    systemd-boot.enable = false;

    grub = {
      enable = true;
      device = lib.mkForce "";
      devices = lib.mkForce [ "/dev/sda" ];
    };
  };

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";
  console = {
    font = "Lat2-Terminus16";
    keyMap = "it";
  };

  networking = {
    # Allow using nmcli/nmtui to manage connections
    networkmanager.enable = true;

    hostName = dockerHost.hostname;

    # Configure a static address under VLAN `10`
    useDHCP = false;
    interfaces.eth0.ipv4.addresses = [
      {
        address = dockerInterface.address;
        prefixLength = dockerInterface.prefix_length;
      }
    ];

    defaultGateway = dockerNetwork.gateway;
    nameservers = dockerNetwork.dns_servers;

    # Open ports in the firewall.
    firewall = {
      enable = true;

      allowedTCPPorts = [
        homelabTopology.services.komodo.port
      ];

      interfaces."tailscale0".allowedTCPPorts = [
        # Allow SSH connections via Tailscale
        22
        # Allow node exporter and cadvisor connections via Tailscale
        homelabTopology.monitoring.node_exporter.port
        homelabTopology.monitoring.targets.docker-vm-cadvisor.port
      ];
    };

  };

  time.timeZone = homelabTopology.site.time_zone;

  # Enable SSH disabling password and root authentication
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "yes";
    };
  };

  # Define a user account.
  users.groups.lore = {
    gid = 1000;
  };
  users.users = {
    lore = {
      # To make sure that docker services stay alive after logout
      linger = true;
      group = "lore";
      uid = 1000;
      isNormalUser = true;
      # Enable sudo and docker for the user.
      extraGroups = [
        "wheel"
        "docker"
      ];
      # Configure the keys used to log into the user.
      openssh.authorizedKeys.keys = [
        homelabTopology.ssh.public_key
      ];
    };

    # Add root key to redeploy the image
    root.openssh.authorizedKeys.keys = [
      homelabTopology.ssh.public_key
    ];
  };

  security.sudo.wheelNeedsPassword = true;

  # Set up rootless docker: https://wiki.nixos.org/wiki/Docker#Rootless_Docker
  virtualisation.docker = {
    # Disable the system wide Docker daemon
    enable = false;

    rootless = {
      enable = true;
      setSocketVariable = true;
      daemon.settings = {
        # Default location for rootless docker's data
        data-root = "/home/lore/.local/docker";
        dns = dockerNetwork.dns_servers;
      };
    };
  };

  # Enable qemu-guest-agent to let Proxmox query the state of the VM
  services.qemuGuest.enable = true;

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
}
