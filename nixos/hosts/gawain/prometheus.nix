{
  config,
  lib,
  homelabTopology,
  ...
}:
let
  targetsByJob = lib.groupBy (target: target.job) (lib.attrValues homelabTopology.monitoring.targets);

  secretPath = name: config.sops.secrets.${name}.path;

  # Alertmanager runs as a dynamic user, so systemd hands it the secrets
  alertmanagerCredentials = "/run/credentials/alertmanager.service";
in
{
  services.prometheus = {
    enable = true;

    globalConfig.scrape_interval = homelabTopology.monitoring.scrape_interval;

    # Alloy pushes the cluster metrics
    extraFlags = [ "--web.enable-remote-write-receiver" ];

    # The Forgejo token only exists on the running machine, not in the build sandbox
    checkConfig = "syntax-only";

    ruleFiles = [
      # ./rules/google-cadvisor.yaml is off: only docker-vm ran cAdvisor, and it is going away
      ./rules/node_alerts.yaml
      ./rules/node_rules.yaml
      ./rules/service_alerts.yaml
      ./rules/smartctl_alerts.yaml
    ];

    scrapeConfigs = [
      {
        job_name = "prometheus";
        static_configs = [ { targets = [ "localhost:${toString config.services.prometheus.port}" ]; } ];
      }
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
        route = {
          receiver = "default";
          group_by = [
            "alertname"
            "host"
            "device"
          ];
          group_wait = "30s";
          group_interval = "5m";
          repeat_interval = "4h";
        };

        receivers = [
          {
            name = "default";
            # ntfy runs on this host and formats the payload with ntfy-templates/
            webhook_configs = [
              {
                url = "http://127.0.0.1:${toString homelabTopology.services.ntfy.port}/alerts?template=homelab";
                http_config.authorization.credentials_file = "${alertmanagerCredentials}/ntfy_token";
                # ntfy rejects templated payloads over 32 KB
                max_alerts = 10;
                send_resolved = true;
              }
            ];
          }
        ];
      };
    };
  };

  systemd.services.alertmanager.serviceConfig.LoadCredential = [
    "ntfy_token:${secretPath "alertmanager/ntfy_token"}"
  ];
}
