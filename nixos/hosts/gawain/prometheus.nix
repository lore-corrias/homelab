# {
#   lib,
#   homelabTopology,
#   ...
# }:
# let
#   targetsByJob = lib.groupBy (target: target.job) (lib.attrValues homelabTopology.monitoring.targets);
# in
# {
#   # https://wiki.nixos.org/wiki/Prometheus
#   # https://nixos.org/manual/nixos/stable/#module-services-prometheus-exporters-configuration
#   # https://github.com/NixOS/nixpkgs/blob/nixos-24.05/nixos/modules/services/monitoring/prometheus/default.nix
#   services.prometheus = {
#     enable = true;
#
#     globalConfig.scrape_interval = homelabTopology.monitoring.scrape_interval;
#
#     ruleFiles = [ "/etc/prometheus/rules/*.yaml" ];
#
#     # Enable and configure the alertmanager service
#     # alertmanager = {
#     #   enable = true;
#     # };
#     # alertmanagers = [
#     #   {
#     #     static_configs = [
#     #       {
#     #         targets = [ "127.0.0.1:9093" ];
#     #       }
#     #     ];
#     #   }
#     # ];
#
#     scrapeConfigs = lib.mapAttrsToList (job: targets: {
#       job_name = job;
#       scheme = (lib.head targets).scheme or "http";
#       static_configs = map (
#         target:
#         {
#           targets = [ "${target.address}:${toString target.port}" ];
#         }
#         // lib.optionalAttrs (target ? labels) { inherit (target) labels; }
#       ) targets;
#     }) targetsByJob;
#   };
# }
