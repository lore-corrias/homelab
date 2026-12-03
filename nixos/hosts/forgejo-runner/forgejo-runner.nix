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
  services.gitea-actions-runner = {
    package = pkgs.forgejo-runner;

    instances.default = {
      enable = true;
      name = "lancelot-runner";
      url = "https://${forgejo.subdomain}.${homelabTopology.site.base_domain}";
      # Obtaining the path to the runner token file may differ
      # tokenFile should be in format TOKEN=<secret>, since it's EnvironmentFile for systemd
      tokenFile = config.sops.secrets."forgejo-runner".path;
      labels = [
        "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:runner-latest@sha256:dafd4e866a92bd72224bbb99643c43a30e2eacdee9535412cd3249aee42186c8"
        "ubuntu-24.04:docker://ghcr.io/catthehacker/ubuntu:runner-24.04@sha256:fbdc2aff90b0b6411f72349859b7803afabde9c0d6419518ea552bb964f35a40"
        "nix-latest:docker://ghcr.io/joschi/forgejo-nix@sha256:29a5942eb8facbcf57354ace953ab3145ee7946fff6303eefefd6aca66013e0d"
        ## optionally provide native execution on the host:
        # "native:host"
      ];
      settings = {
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
}
