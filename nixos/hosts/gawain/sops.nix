# This file is used to setup the SOPS provider to inject
# secrets into NixOS
{ lib, pkgs, ... }:

let
  grafanaSecret = {
    sopsFile = ./secrets/monitoring.yaml;
    owner = "grafana";
    mode = "0400";

    restartUnits = [ "grafana.service" ];
  };
in
{
  sops = {
    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      generateKey = false;
    };

    gnupg.sshKeyPaths = [ ];

    secrets = lib.genAttrs [
      "grafana/admin_password"
      "grafana/secret_key"
      "influxdb/telegraf_username"
      "influxdb/telegraf_password"
      "influxdb/proxmox_username"
      "influxdb/proxmox_password"
    ] (_: grafanaSecret)
    // {
      "tailscale/auth_key" = {
        sopsFile = ./secrets/tailscale_auth_key;
        format = "binary";
        key = "";
        mode = "0400";

        restartUnits = [ "tailscaled.service" ];
      };

      "prometheus/forgejo_token" = {
        sopsFile = ./secrets/monitoring.yaml;
        owner = "prometheus";
        mode = "0400";

        restartUnits = [ "prometheus.service" ];
      };

      # Read by influxdb-setup.service, which runs as root
      "influxdb/admin_password" = {
        sopsFile = ./secrets/monitoring.yaml;
        mode = "0400";

        restartUnits = [ "influxdb-setup.service" ];
      };

      # Root-owned: systemd reads these for LoadCredential=
      "alertmanager/ntfy_token" = {
        sopsFile = ./secrets/monitoring.yaml;
        mode = "0400";

        restartUnits = [ "alertmanager.service" ];
      };

      # The Watchdog's ping URL: whoever has it can fake the pings
      "alertmanager/healthchecks_url" = {
        sopsFile = ./secrets/monitoring.yaml;
        key = "healthckeck_url";
        mode = "0400";

        restartUnits = [ "alertmanager.service" ];
      };

      "ntfy/env" = {
        sopsFile = ./secrets/monitoring.yaml;
        mode = "0400";

        restartUnits = [ "ntfy-sh.service" ];
      };

      # CF_DNS_API_TOKEN=... for the ACME DNS challenge, read by systemd
      "acme/cloudflare_env" = {
        sopsFile = ./secrets/monitoring.yaml;
        mode = "0400";
      };
    };
  };
}
