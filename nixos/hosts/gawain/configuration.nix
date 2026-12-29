# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{
  pkgs,
  homelabTopology,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ./host.nix
    ./prometheus.nix
    ./blackbox.nix
    ./grafana.nix
    ./influxdb.nix
    ./json-exporter.nix
    ./ntfy.nix
    ./kromgo.nix
  ];

  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  # Open ports in the firewall.
  networking = {
    hostName = "gawain";
    domain = "";

    firewall = {
      enable = true;

      allowedTCPPorts = [
        22
      ];

      # Grafana, Prometheus and kromgo are reached by Caddy, InfluxDB by the pushers,
      # ntfy (through the local Caddy) by the phone
      interfaces."tailscale0".allowedTCPPorts = [
        homelabTopology.services.grafana.port
        homelabTopology.services.kromgo.port
        9090 # Prometheus
        8086 # InfluxDB
        443 # ntfy
      ];
    };
    # networking.firewall.allowedUDPPorts = [ ... ];
    # Or disable the firewall altogether.
  };

  system.stateVersion = "26.05";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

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
