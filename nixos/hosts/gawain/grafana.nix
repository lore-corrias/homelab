{
  config,
  homelabTopology,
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
      };

      security = {
        admin_password = fromSecret "grafana/admin_password";
        secret_key = fromSecret "grafana/secret_key";
      };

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
          # The UIDs are the ones the pfSense and Proxmox dashboards refer to
          (influxdb "influxdb-pfsense" "cfvcw7hpzfev4f" "pfsense" "telegraf")
          (influxdb "influxdb-proxmox" "ffvgndbatvhmof" "proxmox" "proxmox")
        ];
      };

      dashboards.settings = {
        apiVersion = 1;
        providers = [
          (dashboardProvider "Monitoring-Lancelot" "${./dashboards}/cfvgprw6apg5cb" {
            folder = "Lancelot";
            folderUid = "cfvgprw6apg5cb";
          })
          (dashboardProvider "Monitoring-Zero" "${./dashboards}/afvgpus1opb0gd" {
            folder = "Zero";
            folderUid = "afvgpus1opb0gd";
          })
          (dashboardProvider "Monitoring" "${./dashboards}/root" { })
        ];
      };
    };
  };
}
