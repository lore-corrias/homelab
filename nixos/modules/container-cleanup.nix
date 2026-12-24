{
  homelabTopology,
  config,
  lib,
  ...
}:
let
  maintenance = homelabTopology.maintenance;

  # Remove unused images older than `image_max_age`. Volumes are never pruned.
  pruneFlags = [
    "--all"
    "--filter"
    "until=${maintenance.docker.image_max_age}"
  ];
in
{
  config = lib.mkMerge [
    # Docker, only where it is enabled
    (lib.mkIf config.virtualisation.docker.enable {
      # Pruning of docker images
      virtualisation.docker.autoPrune = {
        enable = true;
        dates = "weekly";
        flags = pruneFlags;
      };

      # Small systemd service to trim the docker build cache weekly
      systemd.services.docker-builder-prune = {
        description = "Trim the Docker build cache";
        requires = [ "docker.service" ];
        after = [ "docker.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${config.virtualisation.docker.package}/bin/docker builder prune --force --keep-storage ${maintenance.docker.cache_size}";
        };
        startAt = "weekly";
      };
    })

    # Podman, only where it is enabled. It has no build cache limit, so `cache_size`
    # does not apply. Rootless storage of other users is not covered by this timer.
    (lib.mkIf config.virtualisation.podman.enable {
      virtualisation.podman.autoPrune = {
        enable = true;
        dates = "weekly";
        flags = pruneFlags;
      };
    })
  ];
}
