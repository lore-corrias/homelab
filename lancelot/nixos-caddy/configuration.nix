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
  caddyHost = homelabTopology.hosts.nixos_caddy;
  caddyInterface = caddyHost.interfaces.${caddyHost.primary_interface};
  caddyNetwork = homelabTopology.networks.${caddyInterface.network};
in
{
  imports = [
    ./sops.nix
    ./caddy.nix
    ./tailscale.nix
  ];

  networking = {
    hostName = caddyHost.hostname;
    useDHCP = false;
    useNetworkd = true;

    firewall = {
      enable = true;
      allowedTCPPorts = [
        80
        443
      ];
      interfaces."tailscale0".allowedTCPPorts = [
        22
        homelabTopology.stream_routes.forgejo_ssh.listen_port
        9443
        # Allow node exporter and caddy metrics connections via Tailscale
        homelabTopology.monitoring.node_exporter.port
        homelabTopology.monitoring.targets.caddy.port
      ];
    };
  };

  systemd.network.networks."10-uplink" = {
    matchConfig.Name = "en*";
    address = [ "${caddyInterface.address}/${toString caddyInterface.prefix_length}" ];
    routes = [ { Gateway = caddyNetwork.gateway; } ];
    networkConfig.DNS = caddyNetwork.dns_servers;
  };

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

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  boot.loader = {
    systemd-boot.enable = false;
    grub = {
      enable = true;
      device = lib.mkForce "";
      devices = lib.mkForce [ "/dev/sda" ];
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

  users.users = {
    # Add root key to redeploy the image
    root.openssh.authorizedKeys.keys = [
      homelabTopology.ssh.public_key
    ];
  };

  security.sudo.wheelNeedsPassword = true;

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
