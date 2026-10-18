# This file is used to setup the Headscale server with Headplane
# Configuration for headplane is from https://headplane.net/Nix#usage
{
  config,
  homelabTopology,
  pkgs,
  ...
}:

let
  primaryAddress = host: host.interfaces.${host.primary_interface}.address;
  headscaleService = homelabTopology.services.headscale;
  headplaneService = homelabTopology.services.headplane;
  headscaleDomain = "https://${headscaleService.subdomain}.${homelabTopology.site.base_domain}";
  headscaleBaseDomain = homelabTopology.site.base_domain;
  localAddress = primaryAddress homelabTopology.hosts.headscale;
  reverseProxyAddress = primaryAddress homelabTopology.hosts.caddy;
  reverseProxyVpnAddress = homelabTopology.hosts.caddy.vpn_ip;
  routerVpnAddress = homelabTopology.hosts.router.vpn_ip;
  traefikVpnAddress = homelabTopology.kubernetes.traefik.vpn_ip;
  headscalePolicy = pkgs.replaceVars ./policy.hujson {
    caddyVpnAddress = reverseProxyVpnAddress;
    routerVpnAddress = routerVpnAddress;
  };

  privateServices = builtins.filter (service: (service.visibility or "public") == "tailnet") (
    builtins.attrValues homelabTopology.services
  );

  isKubernetesService = service: (service.caddy_target or "direct") == "kubernetes";
  privateServiceDomain = service: "${service.subdomain}.${homelabTopology.site.base_domain}";
  privateServiceAddress =
    service: if isKubernetesService service then traefikVpnAddress else reverseProxyVpnAddress;
in
{
  services = {
    headscale = {
      enable = true;
      address = "0.0.0.0";
      port = headscaleService.port;
      settings = {
        server_url = headscaleDomain;
        trusted_proxies = [ "${reverseProxyAddress}/32" ];
        # The exporter reaches this plaintext gRPC listener only through the host network namespace.
        grpc_listen_addr = "127.0.0.1:50443";
        grpc_allow_insecure = true;
        metrics_listen_addr = "";
        policy = {
          mode = "file";
          path = headscalePolicy;
        };
        dns = {
          magic_dns = true;
          base_domain = "${homelabTopology.site.tailnet_subdomain}.${headscaleBaseDomain}";
          override_local_dns = true;

          # Create a DNS entry per private service as defined in the homelab's topology.
          # Kubernetes services bypass Caddy and connect to Traefik over the Tailnet.
          # To prevent Cloudflare from owning the DNS query, each domain is also added as a
          # split DNS entry, so that public records are not overridden from tailscale
          # nameservers.split = builtins.listToAttrs (
          #   map (service: {
          #     name = privateServiceDomain service;
          #     value = [ "100.100.100.100" ];
          #   }) privateServices
          # );

          # Use the pfSense router as the default DNS server for clients
          nameservers.global = [
            routerVpnAddress
            "1.1.1.1"
            "1.0.0.1"
          ];

          extra_records = map (service: {
            name = privateServiceDomain service;
            type = "A";
            value = privateServiceAddress service;
          }) privateServices;
        };
        # This relay is appended to the public DERP map as a low-latency fallback.
        derp.server = {
          enabled = true;
          region_id = 999;
          region_code = "headscale";
          region_name = "Headscale Embedded DERP";
          stun_listen_addr = "0.0.0.0:3478";
        };
      };
    };

    headplane = {
      enable = true;
      package = pkgs.headplane.override {
        pnpm_10 = pkgs.pnpm_10_latest;
      };
      settings = {
        server = {
          base_url = headscaleDomain;
          host = localAddress;
          port = headplaneService.port;
          cookie_secret_path = config.sops.secrets."headplane/serverCookieSecret".path;
        };
        headscale = {
          url = "http://127.0.0.1:${toString headscaleService.port}";
          public_url = headscaleDomain;
          config_path = config.services.headscale.configFile;
          api_key_path = config.sops.secrets."headplane/headscaleApiKey".path;
        };
        integration.agent = {
          enabled = true;
        };
      };
    };
  };
}
