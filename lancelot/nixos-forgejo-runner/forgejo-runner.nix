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
        "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:runner-latest@sha256:f5b91ec4002735fe75d46a6c4b998c932f7528f57c538ad5d9548975d77d15c8"
        "ubuntu-24.04:docker://ghcr.io/catthehacker/ubuntu:runner-24.04@sha256:e6161fe254c75d470433c91f51b178c305d456e4b582faae158e303963c4ce42"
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
