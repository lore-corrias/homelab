{
  config,
  lib,
  homelabTopology,
  ...
}:
{
  # https://wiki.nixos.org/wiki/Prometheus
  # https://nixos.org/manual/nixos/stable/#module-services-prometheus-exporters-configuration
  # https://github.com/NixOS/nixpkgs/blob/nixos-24.05/nixos/modules/services/monitoring/prometheus/default.nix
  services.prometheus = {
    enable = true;

    globalConfig.scrape_interval = homelabTopology.monitoring.scrape_interval;

    ruleFiles = [ "/etc/prometheus/rules/*.yaml" ];

    # Enable and configure the alertnamanger service
    alertmanager = {
      enable = true;
    };
    alertmanagers = [
      {
        static_configs = [
          {
            targets = [ "127.0.0.1:9093" ];
          }
        ];
      }
    ];

    scrapeConfigs = [
      lib.mapAttrsToList()
      lib.groupBy
      (target: target.job)
      lib.attrValues
      homelabTopology.monitoring.targets
      # map
      # (job: {
      #   job_name = job;
      # })
      # lib.groupBy
      # (x: x.job)
      # homelabTopology.monitoring.targets
    ];

    scrapeConfigs = [
      {
        job_name = "node";
        static_configs = [
          {
            targets = [ "localhost:${toString config.services.prometheus.exporters.node.port}" ];
          }
        ];
      }
    ];
  };
}
