# Turns the state Proxmox pushes to InfluxDB into Prometheus metrics, as
# Prometheus rules can't query InfluxDB. The exporter runs on loopback.
{
  config,
  lib,
  pkgs,
  homelabTopology,
  ...
}:
let
  exporter = config.services.prometheus.exporters.json;
  unit = "prometheus-json-exporter";
  credentials = "/run/credentials/${unit}.service";

  # One statement per metric below. A stopped guest reports an uptime of 0.
  query = lib.concatStringsSep "; " [
    "SELECT last(uptime), last(template) FROM system WHERE time > now() - 5m AND object =~ /qemu|lxc/ GROUP BY host, object, vmid"
    "SELECT last(used), last(total) FROM system WHERE time > now() - 5m AND object = 'storages' GROUP BY host"
  ];
in
{
  services.prometheus = {
    exporters.json = {
      enable = true;
      listenAddress = "127.0.0.1";
      configFile = (pkgs.formats.yaml { }).generate "json-exporter.yml" {
        modules.proxmox = {
          http_client_config.basic_auth = {
            username_file = "${credentials}/username";
            password_file = "${credentials}/password";
          };
          metrics = [
            {
              name = "proxmox_guest";
              type = "object";
              help = "State of a VM or container";
              path = "{.results[0].series[*]}";
              labels = {
                guest = "{.tags.host}";
                type = "{.tags.object}";
                vmid = "{.tags.vmid}";
                template = "{.values[0][2]}";
              };
              values.uptime_seconds = "{.values[0][1]}";
            }
            {
              name = "proxmox_storage";
              type = "object";
              help = "Space of a storage";
              path = "{.results[1].series[*]}";
              labels.storage = "{.tags.host}";
              values = {
                used_bytes = "{.values[0][1]}";
                total_bytes = "{.values[0][2]}";
              };
            }
          ];
        };
      };
    };

    scrapeConfigs = [
      {
        job_name = "proxmox";
        metrics_path = "/probe";
        params = {
          module = [ "proxmox" ];
          target = [ "http://127.0.0.1:8086/query?db=proxmox&q=${lib.escapeURL query}" ];
        };
        static_configs = [
          {
            targets = [ "127.0.0.1:${toString exporter.port}" ];
            labels.host = homelabTopology.hosts.lancelot.hostname;
          }
        ];
      }
    ];
  };

  # The exporter runs as a dynamic user, so systemd hands it the secrets
  systemd.services.${unit}.serviceConfig.LoadCredential = [
    "username:${config.sops.secrets."influxdb/proxmox_username".path}"
    "password:${config.sops.secrets."influxdb/proxmox_password".path}"
  ];
}
