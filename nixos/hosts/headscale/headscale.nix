# This file is used to setup the Headscale server with Headplane
# Configuration for headplane is from https://headplane.net/Nix#usage
{
  config,
  homelabTopology,
  topologyHelpers,
  pkgs,
  lib,
  ...
}:

let
  headscaleService = homelabTopology.services.headscale;
  headplaneService = homelabTopology.services.headplane;
  headscaleDomain = "https://${headscaleService.subdomain}.${homelabTopology.site.base_domain}";
  headscaleBaseDomain = homelabTopology.site.base_domain;
  localAddress = topologyHelpers.getHostPrimaryAddress "headscale";
  reverseProxyAddress = topologyHelpers.getHostPrimaryAddress "caddy";
  routerVpnAddress = homelabTopology.hosts.router.vpn_ip;
  # The ACL policy is generated from the topology (see policy.nix); Headscale reads
  # the JSON as a HuJSON file.
  headscalePolicy = pkgs.writeText "headscale-policy.json" (
    builtins.toJSON (import ./policy.nix { inherit lib homelabTopology; })
  );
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

          # Use the pfSense router as the default DNS server for clients
          nameservers.global = [
            routerVpnAddress
            "1.1.1.1"
            "1.0.0.1"
          ];

          # For each private service, we add a DNS entry to <privateService.subdomain>.lorecorrias.dev
          extra_records =
            map (service: {
              name = topologyHelpers.getServiceDomain service;
              type = "A";
              value = topologyHelpers.getServiceVpnAddress service;
            }) topologyHelpers.privateServices
            # Add DNS entries also to the k8s nodes: k8s-<controller/worker1/worker2>.lorecorrias.dev
            ++ [
              {
                name = "${homelabTopology.kubernetes.configs.controller_hostname}.${homelabTopology.site.base_domain}";
                type = "A";
                value = homelabTopology.kubernetes.controller.vpn_address;
              }
            ]
            # Add DNS entry for nfty (exposed on Gawain directly)
            ++ [
              {
                name = "${homelabTopology.services.ntfy.subdomain}.${homelabTopology.site.base_domain}";
                type = "A";
                value = homelabTopology.hosts.gawain.vpn_ip;
              }
            ]
            ++ lib.mapAttrsToList (k8sWorkerKey: k8sWorkerValues: {
              name = "${homelabTopology.kubernetes.configs.base_worker_hostname}${k8sWorkerKey}.${homelabTopology.site.base_domain}";
              type = "A";
              value = k8sWorkerValues.vpn_address;
            }) homelabTopology.kubernetes.workers;

        };
        # This relay is appended to the public DERP map as a low-latency fallback.
        derp.server = {
          enabled = true;
          region_id = 999;
          region_code = "headscale";
          region_name = "Headscale Embedded DERP";
          stun_listen_addr = "0.0.0.0:3478";
        };
        # Enable OIDC
        oidc = {
          # The client is registered in Kanidm under this name (see kanidm.nix)
          client_id = "headscale";
          issuer = "${config.services.kanidm.server.settings.origin}/oauth2/openid/${config.services.headscale.settings.oidc.client_id}";
          client_secret_path = config.sops.secrets."headscale/oidc_client_secret".path;
          pkce.enabled = true;
          only_start_if_oidc_is_available = false;
        };
      };
    };

    headplane = {
      enable = true;
      settings = {
        server = {
          base_url = "https://${topologyHelpers.getServiceDomain headplaneService}";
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
        # Log in through Kanidm with Headplane's own OIDC client (see kanidm.nix)
        oidc = {
          client_id = "headplane";
          issuer = "${config.services.kanidm.server.settings.origin}/oauth2/openid/${config.services.headplane.settings.oidc.client_id}";
          client_secret_path = config.sops.secrets."headplane/oidc_client_secret".path;
          use_pkce = true;
        };
        integration.agent = {
          enabled = true;
        };
      };
    };
  };
}
