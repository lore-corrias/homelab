{
  pkgs,
  config,
  homelabTopology,
  ...
}:

let
  forgejo = homelabTopology.services.forgejo;
in
{
  services.forgejo-runner = {
    package = pkgs.forgejo-runner;

    instances.default = {
      enable = true;
      # File containing only the runner token (the "token" from the runner's
      # .runner file, paired with the uuid below). No `TOKEN=` prefix.
      secrets.server.connections."forgejo".token_url = config.sops.secrets."forgejo-runner".path;
      labels = [
        "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:runner-latest@sha256:5d3fe75a317690e4f24122aa245a31e40ec97acb3f46e55d53e8ba22ef0d31bf"
        "ubuntu-24.04:docker://ghcr.io/catthehacker/ubuntu:runner-24.04@sha256:1e19d4e1882391ca3cf939cc15aa0b4c65db3b349ba6d7f8bfa9c1600f49519f"
        "nix-latest:docker://ghcr.io/joschi/forgejo-nix@sha256:29a5942eb8facbcf57354ace953ab3145ee7946fff6303eefefd6aca66013e0d"
      ];
      settings = {
        server.connections.forgejo = {
          url = "https://${forgejo.subdomain}.${homelabTopology.site.base_domain}";
          # UUID of forgejo runner instance
          uuid = "b015d84c-1fad-48c1-a8c6-dc7e5bf2bad3";
        };
        # Match an action's timeout
        runner = {
          shutdown_timeout = "90m";
          capacity = 2;
        };
        container = {
          # Mount the host Docker socket in every action job. This allows
          # Buildx to use host Docker without requiring Docker-in-Docker.
          docker_host = "unix:///var/run/docker.sock";
          # Add NET_ADMIN and /dev/net/tun for jobs requiring Tailscale,
          # Mount ci-nix to /nix to maintain a cache across all Nix jobs
          options = "--group-add 131 --cap-add=NET_ADMIN --device=/dev/net/tun -v ci-nix:/nix";
          # The runner ignores any volume not listed here, including the ones
          # in options above
          valid_volumes = [ "ci-nix" ];
        };
      };
    };
  };

  systemd.services.forgejo-runner-default = {
    # Prevent a CI action to restart the runner while it is running. Instead, we
    # add a maintainance window where the runner will restart automatically, in which
    # no job is running.
    restartIfChanged = false;

    serviceConfig.TimeoutStopSec = "5700"; # ~95m
  };
}
