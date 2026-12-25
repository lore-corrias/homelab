# This file is used to setup the Caddy as a reverse proxy
# to access container both inside and outside the docker environment
{
  config,
  pkgs,
  lib,
  homelabTopology,
  topologyHelpers,
  ...
}:

let
  baseDomain = homelabTopology.site.base_domain;

  # Filter out headscale and headplane so we can handle their custom logic manually
  standardServices = lib.filterAttrs (
    name: svc: name != "headscale" && name != "headplane" && (svc.caddy_managed or true)
  ) homelabTopology.services;

  # Kubernetes services are exposed directly through Traefik on the Tailnet.
  caddyServices = lib.filterAttrs (
    _: svc: (svc ? subdomain) && !(topologyHelpers.isKubernetesService svc)
  ) standardServices;

  serviceUpstream =
    svc: "${svc.upstream_scheme or "http"}://${topologyHelpers.getServiceListenAddress svc}";

  # Upstreams serving a certificate from one of our private CAs are verified
  # against that CA only. `upstream_tls_ca` is the CA file's path under nixos/pki/.
  # Upstreams serving a self-signed certificate (e.g. pfSense's webConfigurator)
  # are reached over TLS without verifying the certificate.
  serviceReverseProxy =
    svc:
    if svc ? upstream_tls_ca then
      ''
        reverse_proxy ${serviceUpstream svc} {
          transport http {
            tls_trust_pool file ${../../pki + "/${svc.upstream_tls_ca}"}
          }
        }
      ''
    else if svc.upstream_tls_skip_verify or false then
      ''
        reverse_proxy ${serviceUpstream svc} {
          transport http {
            tls_insecure_skip_verify
          }
        }
      ''
    else
      "reverse_proxy ${serviceUpstream svc}";

  # Source ranges of the tailnet (Headscale's IPv4 CGNAT and IPv6 ULA prefixes)
  tailnetRanges = "100.64.0.0/10 fd7a:115c:a1e0::/48";

  forgejoSsh = homelabTopology.stream_routes.forgejo_ssh;
  forgejoSshTailnetOnly = (forgejoSsh.visibility or "") == "tailnet";

  # Create the virtualHost from the services
  dynamicVirtualHosts = lib.mapAttrs' (
    name: svc:
    lib.nameValuePair "${svc.subdomain}.${baseDomain}" {
      extraConfig = ''
        ${lib.optionalString (svc.visibility or "" == "tailnet") "import tailnet_only"}

        ${serviceReverseProxy svc}
      '';
    }
  ) caddyServices;
in
{
  # The metrics site binds the tailnet address, which doesn't exist yet at boot.
  # Caddy must start anyway: Tailscale reaches Headscale through it.
  boot.kernel.sysctl."net.ipv4.ip_nonlocal_bind" = 1;

  services.caddy = {
    enable = true;

    globalConfig = ''
      servers {
        0rtt off
      }

      layer4 {
        :${toString forgejoSsh.listen_port} {
          ${lib.optionalString forgejoSshTailnetOnly "@tailnet remote_ip ${tailnetRanges}"}
          route ${lib.optionalString forgejoSshTailnetOnly "@tailnet"} {
            proxy ${topologyHelpers.getServiceListenAddress forgejoSsh}
          }
        }
      }

      metrics {
        per_host
        observe_catchall_hosts
      }
    '';

    virtualHosts = dynamicVirtualHosts // {
      # Klodd creates one HTTP hostname per running challenge instance. This
      # wildcard is more specific than the catch-all site below and preserves
      # the Host header so Traefik can select the generated IngressRoute.
      "*.chall.${baseDomain}" = {
        extraConfig = ''
          tls {
            dns cloudflare {
              api_token {env.CF_API_TOKEN}
            }
            resolvers 1.1.1.1 1.0.0.1
          }

          reverse_proxy ${homelabTopology.kubernetes.load_balancer.address}:443 {
            header_up Host {host}

            transport http {
              tls_insecure_skip_verify
            }
          }
        '';
      };

      # Caddy reuses this DNS-validated certificate for exact first-level hosts.
      # Abort prevents the wildcard site from serving unconfigured subdomains.
      "*.${baseDomain}" = {
        extraConfig = ''
          tls {
            dns cloudflare {
              api_token {env.CF_API_TOKEN}
            }
            resolvers 1.1.1.1 1.0.0.1
          }

          abort
        '';
      };

      # Route Headscale control traffic and the Headplane dashboard.
      "${homelabTopology.services.headscale.subdomain}.${baseDomain}" = {
        extraConfig = ''
          handle ${homelabTopology.services.headplane.path_prefix}* {
            reverse_proxy ${topologyHelpers.getServiceListenAddress homelabTopology.services.headplane}
          }

          handle {
            reverse_proxy ${topologyHelpers.getServiceListenAddress homelabTopology.services.headscale} {
              header_up True-Client-IP {remote_host}
              header_up X-Real-IP {remote_host}
            }
          }
        '';
      };

      # Allow the Prometheus host to reach the metrics port
      "http://:2019" = {
        extraConfig = ''
          bind ${homelabTopology.hosts.caddy.vpn_ip}

          @not_prometheus not remote_ip ${homelabTopology.services.prometheus.vpn_ip}
          respond @not_prometheus 403

          @metrics path /metrics
          handle @metrics {
            reverse_proxy 127.0.0.1:2019 {
              header_up Host localhost:2019
            }
          }

          respond 404
        '';
      };
    };

    extraConfig = ''
      # Define the tailnet_only snippet used by the dynamic hosts
      (tailnet_only) {
        @outside_tailnet not remote_ip ${tailnetRanges}
        respond @outside_tailnet 403
      }
    '';

    # Load credentials and secrets from the sops-encrypted env file
    environmentFile = config.sops.secrets."caddy".path;

    # Add cloudflare plugin for TLS certificates
    package = pkgs.caddy.withPlugins {
      plugins = [
        "github.com/caddy-dns/cloudflare@v0.2.4"
        "github.com/mholt/caddy-l4@v0.1.2"
      ];
      hash = "sha256-jxRPv3/EzuwJcwItmORW9H1qmgkOjkD0zeS+8Z6gcAk=";
    };
  };
}
