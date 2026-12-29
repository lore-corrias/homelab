{
  config,
  homelabTopology,
  pkgs,
  ...
}:
let
  domain = "${homelabTopology.services.grafana.subdomain}.${homelabTopology.site.base_domain}";

  # Grafana reads these at runtime, so no secret ends up in the Nix store
  fromSecret = name: "$__file{${config.sops.secrets.${name}.path}}";

  # The folder names are the folder UIDs
  dashboardProvider = name: path: extra: {
    inherit name;
    type = "file";
    disableDeletion = false;
    updateIntervalSeconds = 30;
    allowUiUpdates = false;
    options.path = path;
  } // extra;

  # Ready-made dashboards; the ones in ./dashboards are our own or modified
  readyMade = pkgs.callPackage ./grafana-dashboards.nix { };

  # A provider only reads one directory, so join the two sources
  withOwn =
    folderUid: dashboards:
    pkgs.runCommand "grafana-dashboards-${folderUid}" { } ''
      mkdir $out
      cp ${./dashboards}/${folderUid}/*.json ${dashboards}/*.json $out/
    '';

  # Grafana's own static files, plus ./images under /public/homelab/
  staticFiles = pkgs.runCommand "grafana-static-files" { } ''
    mkdir $out
    ln -s ${config.services.grafana.package}/share/grafana/public/* $out/
    ln -s ${./images} $out/homelab
  '';

  influxdb = name: uid: database: account: {
    inherit name uid;
    type = "influxdb";
    access = "proxy";
    url = "http://127.0.0.1:8086";
    user = fromSecret "influxdb/${account}_username";
    editable = false;
    jsonData = {
      dbName = database;
      httpMode = "GET";
    };
    secureJsonData.password = fromSecret "influxdb/${account}_password";
  };
in
{
  services.grafana = {
    enable = true;

    settings = {
      server = {
        # Caddy connects over the tailnet; the firewall only opens tailscale0
        http_addr = "0.0.0.0";
        http_port = homelabTopology.services.grafana.port;
        inherit domain;
        root_url = "https://${domain}/";
        enforce_domain = true;
        static_root_path = "${staticFiles}";
      };

      security = {
        admin_password = fromSecret "grafana/admin_password";
        secret_key = fromSecret "grafana/secret_key";
      };

      # The UID of dashboards/root/home.json
      users.home_page = "/d/homelab-home";

      analytics.reporting_enabled = false;
    };

    provision = {
      enable = true;

      datasources.settings = {
        apiVersion = 1;
        datasources = [
          {
            name = "Prometheus";
            uid = "prometheus";
            type = "prometheus";
            access = "proxy";
            url = "http://127.0.0.1:${toString config.services.prometheus.port}";
            isDefault = true;
            editable = false;
            jsonData.timeInterval = homelabTopology.monitoring.scrape_interval;
          }
          {
            name = "Alertmanager";
            uid = "cfva4otw7uc5ca";
            type = "alertmanager";
            access = "proxy";
            url = "http://127.0.0.1:${toString config.services.prometheus.alertmanager.port}";
            editable = false;
            jsonData.implementation = "prometheus";
          }
          (influxdb "influxdb-pfsense" "cfvcw7hpzfev4f" "pfsense" "telegraf")
          # The UID is the one the Proxmox dashboard refers to
          (influxdb "influxdb-proxmox" "ffvgndbatvhmof" "proxmox" "proxmox")
        ];
      };

      dashboards.settings = {
        apiVersion = 1;
        providers = [
          (dashboardProvider "Monitoring-Lancelot" (withOwn "cfvgprw6apg5cb" readyMade.lancelot) {
            folder = "Lancelot";
            folderUid = "cfvgprw6apg5cb";
          })
          (dashboardProvider "Monitoring-Zero" (withOwn "afvgpus1opb0gd" readyMade.zero) {
            folder = "Zero";
            folderUid = "afvgpus1opb0gd";
          })
          (dashboardProvider "Kubernetes" readyMade.kubernetes {
            folder = "Kubernetes";
            folderUid = "kubernetes";
          })
          (dashboardProvider "Monitoring-Stack" (withOwn "monitoring" readyMade.monitoring) {
            folder = "Monitoring";
            folderUid = "monitoring";
          })
          (dashboardProvider "Monitoring" "${./dashboards}/root" { })
        ];
      };
    };
  };
}
