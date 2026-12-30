{
  config,
  homelabTopology,
  ...
}:

let
  headscaleHost = homelabTopology.hosts.headscale;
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
      image = "docker.io/adinhodovic/tailscale-exporter:0.8.0@sha256:a75a5303f3d7a41c042155196d8e02821b03b7f733bdf6f8f0354e64aabedd50";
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
