# Turns JSON answers into Prometheus metrics: the state Proxmox pushes to InfluxDB,
# as Prometheus rules can't query InfluxDB, and the results of the Forgejo workflows,
# for the README badges (see kromgo.nix). Both share one exporter, on loopback,
# because it reads a single configuration file.
{
  config,
  lib,
  pkgs,
  homelabTopology,
  topologyHelpers,
  ...
}:
let
  exporter = config.services.prometheus.exporters.json;
  unit = "prometheus-json-exporter";
  credentials = "/run/credentials/${unit}.service";

  forgejo = homelabTopology.services.forgejo;

  # One statement per metric below. A stopped guest reports an uptime of 0.
  query = lib.concatStringsSep "; " [
    "SELECT last(uptime), last(template) FROM system WHERE time > now() - 5m AND object =~ /qemu|lxc/ GROUP BY host, object, vmid"
    "SELECT last(used), last(total) FROM system WHERE time > now() - 5m AND object = 'storages' GROUP BY host"
  ];

  # The last finished run of a workflow on main, the only branch they run on when
  # pushed. Forgejo ignores `limit` without `page`.
  lastRunUrl =
    workflow:
    "https://${topologyHelpers.getServiceDomain forgejo}/api/v1/repos/lore-corrias/homelab/actions/runs"
    + "?workflow_id=${workflow}.yml&event=push&status=success&status=failure&page=1&limit=1";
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
        modules.forgejo.metrics = [
          {
            name = "forgejo_workflow";
            type = "object";
            help = "Last finished run of a workflow on main, with its result as a label";
            path = "{.workflow_runs[*]}";
            labels.status = "{.status}";
            values.last_run = "1";
          }
        ];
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
      {
        job_name = "forgejo-workflows";
        metrics_path = "/probe";
        params.module = [ "forgejo" ];
        # Runs take minutes, but the result must be newer than Prometheus' 5 minutes lookback
        scrape_interval = "2m";
        static_configs =
          map
            (workflow: {
              targets = [ "127.0.0.1:${toString exporter.port}" ];
              labels = {
                inherit workflow;
                host = homelabTopology.hosts.${forgejo.host}.hostname;
                __param_target = lastRunUrl workflow;
              };
            })
            [
              "nix-ci"
              "flux-ci"
              "docker-ci"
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
