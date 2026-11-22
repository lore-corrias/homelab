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
        "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:runner-latest@sha256:4df370ad10400732547a9a2e27fb005609de795530886368b42b2ff157a1c11e"
        "ubuntu-24.04:docker://ghcr.io/catthehacker/ubuntu:runner-24.04@sha256:de54e3a77527cbb435d3a985b483fe6226b60cc4847aea7bc85def6ce539f3e1"
        "nix-latest:docker://ghcr.io/joschi/forgejo-nix@sha256:29a5942eb8facbcf57354ace953ab3145ee7946fff6303eefefd6aca66013e0d"
        ## optionally provide native execution on the host:
        # "native:host"
      ];
      settings = {
        container = {
          # Mount the host Docker socket in every action job. This allows
          # Buildx to use host Docker without requiring Docker-in-Docker.
          docker_host = "unix:///var/run/docker.sock";
          options = "--group-add 131 --cap-add=NET_ADMIN --device=/dev/net/tun";
        };
      };
    };
  };
}
