{ config, homelabTopology, ... }:
let
  service = homelabTopology.services.ntfy;
  domain = "${service.subdomain}.${homelabTopology.site.base_domain}";
in
{
  services.ntfy-sh = {
    enable = true;
    environmentFile = config.sops.secrets."ntfy/env".path;
    settings = {
      base-url = "https://${domain}";

      # Localhost only: a reverse proxy on this host will terminate TLS
      listen-http = "127.0.0.1:${toString service.port}";
      behind-proxy = true;

      auth-default-access = "deny-all";
      enable-login = true;

      # iOS push: ntfy.sh only receives a wake-up request, not the message
      upstream-base-url = "https://ntfy.sh";

      cache-duration = "72h";

      # Message layout for the alerts Alertmanager posts
      template-dir = "${./ntfy-templates}";
    };
  };

  # Certificate through the DNS-01 challenge
  security.acme = {
    acceptTerms = true;
    certs.${domain} = {
      dnsProvider = "cloudflare";
      # Not the tailnet's resolvers, which answer for this domain themselves
      dnsResolver = "1.1.1.1:53";
      environmentFile = config.sops.secrets."acme/cloudflare_env".path;
      group = config.services.caddy.group;
      reloadServices = [ "caddy.service" ];
    };
  };

  # TLS in front of ntfy, but only open for the tailnet
  services.caddy = {
    enable = true;
    virtualHosts.${domain} = {
      useACMEHost = domain;
      extraConfig = "reverse_proxy 127.0.0.1:${toString service.port}";
    };
  };
}
