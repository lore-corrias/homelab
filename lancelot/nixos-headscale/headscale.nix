# This file is used to setup the Headscale server with Headplane
# Configuration for headplane is from https://headplane.net/Nix#usage
{
  config,
  homelabTopology,
  ...
}:

let
  primaryAddress = host: host.interfaces.${host.primary_interface}.address;
  headscaleService = homelabTopology.services.headscale;
  headplaneService = homelabTopology.services.headplane;
  headscaleDomain = "https://${headscaleService.subdomain}.${homelabTopology.site.base_domain}";
  headscaleBaseDomain = homelabTopology.site.base_domain;
  localAddress = primaryAddress homelabTopology.hosts.nixos_headscale;
  reverseProxyAddress = primaryAddress homelabTopology.hosts.nixos_caddy;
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
        dns = {
          base_domain = "${homelabTopology.site.tailnet_subdomain}.${headscaleBaseDomain}";
          override_local_dns = false;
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
