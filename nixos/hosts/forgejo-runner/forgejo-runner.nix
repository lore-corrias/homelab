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
        "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:runner-latest@sha256:b0644acb2a7e064b888dd7304c991266a47c9797c3be604d8a42ff6781fffb31"
        "ubuntu-24.04:docker://ghcr.io/catthehacker/ubuntu:runner-24.04@sha256:c2257717d57fc24678145801025a769d2482d139c0d5f3d5dd889e9a06ee2bd6"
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
