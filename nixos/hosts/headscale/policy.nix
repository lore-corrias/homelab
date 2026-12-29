# Headscale ACL policy, generated from the homelab topology (the same source of
# truth as the pfSense rules): Caddy and router addresses, the Forgejo SSH port and
# the metrics ports all come from `homelab-topology/`. headscale.nix renders this
# attribute set to JSON, which Headscale accepts as a HuJSON policy file.
#
# Rules are default-deny: a node can only start the connections listed here.
{ lib, homelabTopology }:

let
  inherit (homelabTopology)
    hosts
    monitoring
    services
    stream_routes
    ;

  http = 80;
  https = 443;

  # Metrics ports scraped on tailnet hosts: every monitoring target, plus the
  # Proxmox exporter, which has no target in the topology yet.
  proxmoxExporterPort = 9221;
  scrapedPorts = lib.unique (lib.mapAttrsToList (_: target: target.port) monitoring.targets) ++ [
    proxmoxExporterPort
  ];

  # "host:port" destinations, for a host alias or a tag
  to = dst: ports: map (port: "${dst}:${toString port}") ports;
in
{
  groups."group:admin" = [
    "lore@"
    "chri@"
  ];

  tagOwners = lib.genAttrs [
    # Reverse proxies terminate Tailnet traffic for private services.
    "tag:reverse-proxy"
    # Internal devices can be administered directly over the Tailnet.
    "tag:internal"
    # Metrics containers have access to metric ports of other peers.
    "tag:metrics"
    # Kubernetes nodes
    "tag:k8s"
    # Traefik accepts Tailnet traffic for Kubernetes services.
    "tag:k8s-ingress"
    # Alloy can contact the endpoints in Gawain
    "tag:alloy"
    # Tailscale forgejo actions CI ephemeral devices
    "tag:github-ci"
    # NixOS VMs managed by Colmena
    "tag:nixos"
  ] (_: [ "group:admin" ]);

  hosts = {
    caddy = "${hosts.caddy.vpn_ip}/32";
    router = "${hosts.router.vpn_ip}/32";
  };

  acls = [
    # Tailnet members can reach private HTTP services and Forgejo SSH through Caddy.
    {
      action = "accept";
      src = [ "autogroup:member" ];
      proto = "tcp";
      dst = to "caddy" [
        http
        https
        stream_routes.forgejo_ssh.listen_port
      ];
    }

    # Kubernetes nodes use Caddy as the private OCI registry endpoint.
    {
      action = "accept";
      src = [ "tag:k8s" ];
      proto = "tcp";
      dst = to "caddy" [ https ];
    }

    # Tailnet members and github actions access Kubernetes services through Traefik directly.
    {
      action = "accept";
      src = [
        "autogroup:member"
        "tag:github-ci"
      ];
      proto = "tcp";
      dst = to "tag:k8s-ingress" [
        http
        https
      ];
    }

    # Permit the monitoring VPS to scrape explicitly exposed metrics.
    {
      action = "accept";
      src = [ "tag:metrics" ];
      proto = "tcp";
      dst = to "tag:internal" scrapedPorts;
    }

    # The same for the NixOS hosts. The LLM VM runs downloaded models and code, so it
    # stays out of `tag:internal`, which would also let it reach Caddy and InfluxDB.
    {
      action = "accept";
      src = [ "tag:metrics" ];
      proto = "tcp";
      dst = to "tag:nixos" scrapedPorts;
    }

    # Blackbox probes: the services behind Caddy and Traefik, and a ping per host
    {
      action = "accept";
      src = [ "tag:metrics" ];
      proto = "tcp";
      dst = to "caddy" [ https ] ++ to "tag:k8s-ingress" [ https ];
    }
    {
      action = "accept";
      src = [ "tag:metrics" ];
      proto = "icmp";
      dst = [
        "tag:internal:*"
        "tag:nixos:*"
        "caddy:*"
        "router:*"
      ];
    }

    # Allow push metrics systems to connect to the external VPS (influxdb), and
    # Forgejo to send its webhooks to ntfy there (https)
    {
      action = "accept";
      src = [ "tag:internal" ];
      proto = "tcp";
      dst = to "tag:metrics" [
        https
        8086
      ];
    }

    # Allow k8s' Alloy to push to Prometheus through Caddy
    {
      action = "accept";
      src = [ "tag:alloy" ];
      proto = "tcp";
      dst = to "caddy" [ https ];
    }

    # Allow internal containers to reach Caddy
    {
      action = "accept";
      src = [ "tag:internal" ];
      proto = "tcp";
      dst = to "caddy" [
        http
        https
      ];
    }

    # Allow CI containers to reach Caddy
    {
      action = "accept";
      src = [ "tag:github-ci" ];
      proto = "tcp";
      dst = to "caddy" [ https ];
    }

    # Allow CI containers to reach NixOS hosts via SSH
    {
      action = "accept";
      src = [ "tag:github-ci" ];
      proto = "tcp";
      dst = to "tag:nixos" [ 22 ];
    }

    # The reverse proxy can reach Grafana, Prometheus and kromgo
    {
      action = "accept";
      src = [ "tag:reverse-proxy" ];
      proto = "tcp";
      dst = to "tag:metrics" [
        3000
        9090
        services.kromgo.port
      ];
    }

    # Administrators can access every TCP/UDP port on tagged infrastructure.
    {
      action = "accept";
      src = [ "group:admin" ];
      dst = [ "*:*" ];
    }

    # Allow connections to the DNS server of the router
    {
      action = "accept";
      src = [ "*" ];
      proto = "tcp";
      dst = to "router" [ 53 ];
    }
    {
      action = "accept";
      src = [ "*" ];
      proto = "udp";
      dst = to "router" [ 53 ];
    }

    # Administrators can also ping tagged infrastructure.
    {
      action = "accept";
      src = [ "group:admin" ];
      proto = "icmp";
      dst = [ "*:*" ];
    }
  ];
}
