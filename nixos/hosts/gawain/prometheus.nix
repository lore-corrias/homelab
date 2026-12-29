{
  config,
  lib,
  homelabTopology,
  ...
}:
let
  targetsByJob = lib.groupBy (target: target.job) (lib.attrValues homelabTopology.monitoring.targets);

  # The monitoring stack itself, scraped over loopback. It stays out of the
  # topology, whose target ports are also opened in the Headscale policy.
  localJob = job: port: {
    job_name = job;
    static_configs = [
      {
        targets = [ "localhost:${toString port}" ];
        labels.host = homelabTopology.hosts.gawain.hostname;
      }
    ];
  };

  secretPath = name: config.sops.secrets.${name}.path;

  # Alertmanager runs as a dynamic user, so systemd hands it the secrets
  alertmanagerCredentials = "/run/credentials/alertmanager.service";

  hostname = host: homelabTopology.hosts.${host}.hostname;

  # Critical alerts are sent at once, one notification per host and device
  critical = {
    matchers = [ ''severity="critical"'' ];
    group_by = [
      "alertname"
      "host"
      "device"
    ];
    group_wait = "10s";
    group_interval = "2m";
    repeat_interval = "4h";
  };

  # tuppr's window in kubernetes/infrastructure/tuppr/upgrades/
  clusterMaintenance = "cluster-maintenance";
in
{
  services.prometheus = {
    enable = true;

    globalConfig.scrape_interval = homelabTopology.monitoring.scrape_interval;

    # Set explicitly: the 15 days default is dropped once a size limit is set
    retentionTime = "15d";

    extraFlags = [
      # Alloy pushes the cluster metrics
      "--web.enable-remote-write-receiver"
      # Normal use is 3-4 GB. PrometheusTSDBSizeHigh warns at 80%.
      "--storage.tsdb.retention.size=10GB"
    ];

    # The Forgejo token only exists on the running machine, not in the build sandbox
    checkConfig = "syntax-only";

    ruleFiles = [
      # ./rules/google-cadvisor.yaml is off: only docker-vm ran cAdvisor, and it is going away
      ./rules/kubernetes_alerts.yaml
      ./rules/lancelot_alerts.yaml
      ./rules/monitoring_alerts.yaml
      ./rules/node_alerts.yaml
      ./rules/node_rules.yaml
      ./rules/service_alerts.yaml
      ./rules/smartctl_alerts.yaml
    ];

    scrapeConfigs = [
      (localJob "prometheus" config.services.prometheus.port)
      (localJob "alertmanager" config.services.prometheus.alertmanager.port)
      (localJob "blackbox-exporter" config.services.prometheus.exporters.blackbox.port)
      (
        localJob "grafana" homelabTopology.services.grafana.port
        // {
          # Most of Grafana's ~7600 series are histogram buckets, only useful
          # for latency percentiles
          metric_relabel_configs = [
            {
              source_labels = [ "__name__" ];
              regex = ".+_bucket";
              action = "drop";
            }
          ];
        }
      )
    ]
    ++ lib.mapAttrsToList (
      job: targets:
      {
        job_name = job;
        scheme = (lib.head targets).scheme or "http";
        static_configs = map (
          target:
          {
            targets = [ "${target.address}:${toString target.port}" ];
          }
          // lib.optionalAttrs (target ? labels) { inherit (target) labels; }
        ) targets;
      }
      // lib.optionalAttrs (job == "forgejo") {
        authorization.credentials_file = secretPath "prometheus/forgejo_token";
      }
    ) targetsByJob;

    alertmanagers = [
      {
        static_configs = [
          { targets = [ "127.0.0.1:${toString config.services.prometheus.alertmanager.port}" ]; }
        ];
      }
    ];

    alertmanager = {
      enable = true;
      listenAddress = "127.0.0.1";

      # The module runs this through envsubst: a literal `$` must be written `$$`
      configuration = {
        # Anything that is not critical is grouped and repeated once a day
        route = {
          receiver = "default";
          group_by = [ "alertname" ];
          group_wait = "2m";
          group_interval = "30m";
          repeat_interval = "24h";

          routes = [
            # Always firing: healthchecks.io raises the alarm when the pings stop
            {
              receiver = "watchdog";
              matchers = [ ''alertname="Watchdog"'' ];
              group_wait = "0s";
              group_interval = "1m";
              repeat_interval = "5m";
            }
            {
              matchers = [ ''cluster="homelab"'' ];
              mute_time_intervals = [ clusterMaintenance ];
              # Child routes don't inherit the mute
              routes = [ (critical // { mute_time_intervals = [ clusterMaintenance ]; }) ];
            }
            critical
          ];
        };

        # The nodes restart one by one. What still fires at the end is sent then.
        time_intervals = [
          {
            name = clusterMaintenance;
            time_intervals = [
              {
                weekdays = [ "sunday" ];
                times = [
                  {
                    start_time = "04:00";
                    end_time = "08:00";
                  }
                ];
                location = homelabTopology.site.time_zone;
              }
            ];
          }
        ];

        # Only send the cause, not what it takes down
        inhibit_rules = [
          # A host and everything on it
          {
            source_matchers = [ ''alertname="HostDown"'' ];
            target_matchers = [
              ''alertname!="HostDown"''
              ''host!=""''
            ];
            equal = [ "host" ];
          }
          # The router: every host but Lancelot and Gawain is behind it
          {
            source_matchers = [
              ''alertname="HostDown"''
              ''host="${hostname "router"}"''
            ];
            target_matchers = [
              ''host!~"${hostname "router"}|${hostname "lancelot"}|${hostname "gawain"}"''
              ''alertname=~"HostDown|TargetDown|ServiceDown"''
            ];
          }
          {
            source_matchers = [
              ''alertname="HostDown"''
              ''host="${hostname "router"}"''
            ];
            target_matchers = [ ''cluster="homelab"'' ];
          }
          # Caddy, in front of every service but ntfy
          {
            source_matchers = [
              ''alertname="HostDown"''
              ''host="${hostname "caddy"}"''
            ];
            target_matchers = [
              ''alertname="ServiceDown"''
              ''service!="ntfy"''
            ];
          }
          # The two levels of the same alert
          {
            source_matchers = [ ''severity="critical"'' ];
            target_matchers = [ ''severity=~"warning|info"'' ];
            equal = [
              "alertname"
              "instance"
              "device"
              "mountpoint"
            ];
          }
        ];

        receivers = [
          {
            name = "default";
            # ntfy runs on this host and formats the payload with ntfy-templates/
            webhook_configs = [
              {
                url = "http://127.0.0.1:${toString homelabTopology.services.ntfy.port}/alerts?template=homelab";
                http_config.authorization.credentials_file = "${alertmanagerCredentials}/ntfy_token";
                # ntfy rejects templated payloads over 128 KB
                max_alerts = 10;
                send_resolved = true;
              }
            ];
          }
          {
            name = "watchdog";
            webhook_configs = [
              {
                url_file = "${alertmanagerCredentials}/healthchecks_url";
                # A resolved Watchdog would count as one more ping
                send_resolved = false;
              }
            ];
          }
        ];
      };
    };
  };

  systemd.services.alertmanager.serviceConfig.LoadCredential = [
    "ntfy_token:${secretPath "alertmanager/ntfy_token"}"
    "healthchecks_url:${secretPath "alertmanager/healthchecks_url"}"
  ];
}
