# This file is used to setup the Caddy as a reverse proxy
# to access container both inside and outside the docker environment
{
  config,
  pkgs,
  homelabTopology,
  ...
}:

let
  primaryAddress = host: host.interfaces.${host.primary_interface}.address;
  komodo = homelabTopology.services.komodo;
  forgejo = homelabTopology.services.forgejo;
  headscale = homelabTopology.services.headscale;
  headplane = homelabTopology.services.headplane;
  routerUi = homelabTopology.services.router_ui;
  forgejoSsh = homelabTopology.stream_routes.forgejo_ssh;
in
{
  services.caddy = {
    enable = true;
    configFile = ./caddy/Caddyfile;

    # Load credentials and secrets from the sops-encrypted env file
    environmentFile = config.sops.secrets."caddy".path;

    # Add cloudflare plugin for TLS certificates
    package = pkgs.caddy.withPlugins {
      plugins = [
        "github.com/caddy-dns/cloudflare@v0.2.4"
        "github.com/mholt/caddy-l4@v0.1.2"
      ];
      hash = "sha256-6HJkIfqacmsEaubClOVjzPM+7Jy5Z7xHVORzf6+5OxU=";
    };
  };

  systemd.services.caddy.environment = {
    TOPOLOGY_BASE_DOMAIN = homelabTopology.site.base_domain;
    TOPOLOGY_KOMODO_SUBDOMAIN = komodo.subdomain;
    TOPOLOGY_KOMODO_PORT = toString komodo.port;
    TOPOLOGY_FORGEJO_SUBDOMAIN = forgejo.subdomain;
    TOPOLOGY_FORGEJO_PORT = toString forgejo.port;
    TOPOLOGY_HEADSCALE_SUBDOMAIN = headscale.subdomain;
    TOPOLOGY_HEADSCALE_PORT = toString headscale.port;
    TOPOLOGY_HEADPLANE_PORT = toString headplane.port;
    TOPOLOGY_HEADPLANE_PATH_PREFIX = headplane.path_prefix;
    TOPOLOGY_ROUTER_SUBDOMAIN = routerUi.subdomain;
    TOPOLOGY_ROUTER_UI_PORT = toString routerUi.port;
    TOPOLOGY_FORGEJO_SSH_LISTEN_PORT = toString forgejoSsh.listen_port;
    TOPOLOGY_FORGEJO_SSH_PORT = toString forgejoSsh.port;
    TOPOLOGY_NIXOS_DOCKER_ADDRESS = primaryAddress homelabTopology.hosts.nixos_docker;
    TOPOLOGY_ZERO_ADDRESS = primaryAddress homelabTopology.hosts.zero;
    TOPOLOGY_HEADSCALE_ADDRESS = primaryAddress homelabTopology.hosts.nixos_headscale;
    TOPOLOGY_ROUTER_WAN_ADDRESS = homelabTopology.hosts.router.interfaces.wan.address;
    GRAFANA_SUBDOMAIN = homelabTopology.services.grafana.subdomain;
    GRAFANA_ADDRESS = homelabTopology.services.grafana.vpn_ip;
    GRAFANA_PORT = toString homelabTopology.services.grafana.port;
    CADDY_TAILSCALE_ADDRESS = homelabTopology.hosts.nixos_caddy.vpn_ip;
  };
}
