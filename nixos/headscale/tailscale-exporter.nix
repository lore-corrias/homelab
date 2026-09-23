{
  config,
  homelabTopology,
  ...
}:

let
  headscaleHost = homelabTopology.hosts.nixos_headscale;
  headscaleAddress = headscaleHost.vpn_ip;
in
{
  users.groups.tailscale-exporter = {
    gid = 1001;
  };
  users.users.tailscale-exporter = {
    uid = 1001;
    isSystemUser = true;
    group = "tailscale-exporter";
  };

  virtualisation.oci-containers = {
    backend = "docker";

    containers.tailscale-exporter = {
      image = "docker.io/adinhodovic/tailscale-exporter:0.6.1@sha256:1c4f381babe8d4e0c4fa03b9954a56079f06bfe046e63442820fe03216a11fe9";
      pull = "missing";
      entrypoint = "/bin/sh";
      cmd = [
        "-ec"
        ''
          export HEADSCALE_API_KEY="$(cat /run/secrets/headscale_api_key)"
          exec /app/tailscale-exporter --listen-address ${headscaleAddress}:${toString homelabTopology.monitoring.targets.headscale.port}
        ''
      ];
      environment = {
        HEADSCALE_ADDRESS = "127.0.0.1:50443";
        HEADSCALE_INSECURE = "true";
      };
      volumes = [
        "${config.sops.secrets."tailscale-exporter/apiKey".path}:/run/secrets/headscale_api_key:ro"
      ];
      user = "1001:1001";
      capabilities.ALL = false;
      extraOptions = [
        "--network=host"
        "--read-only"
        "--security-opt=no-new-privileges:true"
      ];
    };
  };

  systemd.services.docker-tailscale-exporter = {
    after = [ "headscale.service" ];
    requires = [ "headscale.service" ];
    unitConfig.RequiresMountsFor = config.sops.secrets."tailscale-exporter/apiKey".path;
  };
}
