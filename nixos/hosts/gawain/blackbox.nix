# Probes the homelab from outside: HTTP and TLS of the services in services.toml,
# and a ping for the hosts in `monitoring.ping`. The exporter runs on loopback and
# Prometheus passes it the target of each probe.
{
  config,
  lib,
  pkgs,
  homelabTopology,
  topologyHelpers,
  ...
}:
let
  exporter = config.services.prometheus.exporters.blackbox;
  exporterAddress = "127.0.0.1:${toString exporter.port}";

  probedServices = lib.filterAttrs (
    _: service: (service ? subdomain) && (service.probe or true)
  ) homelabTopology.services;

  # Send every target to the exporter as a parameter, and keep it as `instance`
  probeJob =
    {
      job,
      module,
      interval,
      targets,
    }:
    {
      job_name = job;
      scrape_interval = interval;
      metrics_path = "/probe";
      params.module = [ module ];
      static_configs = targets;
      relabel_configs = [
        {
          source_labels = [ "__address__" ];
          target_label = "__param_target";
        }
        {
          source_labels = [ "__param_target" ];
          target_label = "instance";
        }
        {
          target_label = "__address__";
          replacement = exporterAddress;
        }
      ];
    };
in
{
  services.prometheus = {
    exporters.blackbox = {
      enable = true;
      listenAddress = "127.0.0.1";
      configFile = (pkgs.formats.yaml { }).generate "blackbox.yml" {
        modules = {
          # Any 2xx answer over a valid TLS connection
          https_2xx = {
            prober = "http";
            timeout = "8s";
            http = {
              preferred_ip_protocol = "ip4";
              fail_if_not_ssl = true;
            };
          };
          ping = {
            prober = "icmp";
            timeout = "5s";
            icmp.preferred_ip_protocol = "ip4";
          };
        };
      };
    };

    scrapeConfigs = [
      (probeJob {
        job = "blackbox-http";
        module = "https_2xx";
        interval = "60s";
        targets = lib.mapAttrsToList (name: service: {
          targets = [ "https://${topologyHelpers.getServiceDomain service}${service.probe_path or "/"}" ];
          # Alertmanager uses these to tell which host or cluster a service needs
          labels = {
            service = name;
          }
          // lib.optionalAttrs (service ? host) {
            host = homelabTopology.hosts.${service.host}.hostname;
          }
          // lib.optionalAttrs ((service.caddy_target or "") == "kubernetes") { cluster = "homelab"; };
        }) probedServices;
      })
      (probeJob {
        job = "blackbox-ping";
        module = "ping";
        interval = homelabTopology.monitoring.scrape_interval;
        targets = lib.mapAttrsToList (host: address: {
          targets = [ address ];
          labels.host = homelabTopology.hosts.${host}.hostname;
        }) homelabTopology.monitoring.ping;
      })
    ];
  };
}
