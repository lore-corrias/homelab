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
      ./rules/google-cadvisor.yaml
      ./rules/node_alerts.yaml
      ./rules/node_rules.yaml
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
          receiver = "telegram";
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
            name = "telegram";
            telegram_configs = [
              {
                bot_token_file = "${alertmanagerCredentials}/telegram_token";
                chat_id_file = "${alertmanagerCredentials}/telegram_chat_id";
                parse_mode = "HTML";
                send_resolved = true;
                message = ''
                  {{ range .Alerts -}}
                  <b>[{{ .Status | toUpper }}] {{ .Labels.alertname }}</b>
                  {{ with .Labels.host }}Host: {{ . }}
                  {{ end }}{{ with .Labels.device }}Device: {{ . }}
                  {{ end }}{{ with .Annotations.summary }}{{ . }}
                  {{ end }}{{ with .Annotations.description }}{{ . }}
                  {{ end }}{{ end }}'';
              }
            ];
          }
        ];
      };
    };
  };

  systemd.services.alertmanager.serviceConfig.LoadCredential = [
    "telegram_token:${secretPath "alertmanager/telegram_token"}"
    "telegram_chat_id:${secretPath "alertmanager/telegram_chat_id"}"
  ];
}
