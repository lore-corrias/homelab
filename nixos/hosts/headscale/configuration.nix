# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{
  pkgs,
  homelabTopology,
  topologyHelpers,
  ...
}:

let
  caddyAddress = topologyHelpers.getHostPrimaryAddress "caddy";
in
{
  imports = [
    ./sops.nix
    ./headscale.nix
    ./kanidm.nix
    ./tailscale.nix
    ./tailscale-exporter.nix
  ];

  networking = {
    # The firewall backend that supports per-source rules (`extraInputRules`)
    nftables.enable = true;

    # Open ports in the firewall.
    firewall = {
      enable = true;

      # Headscale, Headplane and Kanidm are reached only through Caddy, so other
      # hosts on this VLAN (such as the CI runner) cannot connect to them directly.
      extraInputRules = ''
        ip saddr ${caddyAddress} tcp dport { ${toString homelabTopology.services.headplane.port}, ${toString homelabTopology.services.headscale.port}, ${toString homelabTopology.services.kanidm.port} } accept
      '';

      # Headscale's embedded DERP uses STUN to help clients discover UDP endpoints.
      allowedUDPPorts = [ 3478 ];

      interfaces."tailscale0".allowedTCPPorts = [
        # Allow connecting to the tailscale node exporter via Tailscale
        homelabTopology.monitoring.targets.headscale.port
        # Allow node exporter connections via Tailscale
        homelabTopology.monitoring.targets.headscale-node.port
      ];
    };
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

  # Proxmox supplies the hostname, address, gateway, and DNS for this LXC.
  # The imported module enables systemd-networkd to consume that configuration.
  proxmoxLXC = {
    manageHostName = false;
    manageNetwork = false;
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
