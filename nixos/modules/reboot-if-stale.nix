# Reboots the host if an update made the running kernel stale. This is mainly used
# by llm_vm to prevent NVIDIA drivers failures. Loaded on all VMs but enabled only
# by setting homelab.rebootIfStale.enable = true;
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.homelab.rebootIfStale;
in
{
  options.homelab.rebootIfStale = {
    enable = lib.mkEnableOption "rebooting right after a deploy that makes the kernel or its modules stale";

    delay = lib.mkOption {
      type = lib.types.str;
      default = "2min";
      description = ''
        How long to wait before rebooting
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # The triggers change the unit whenever the kernel or its modules do, so
    # switch-to-configuration restarts it and the check runs again. At boot it
    # runs too, finds the generations equal and does nothing.
    systemd.services.reboot-if-stale = {
      description = "Schedule a reboot if a switch made the kernel or modules stale";
      wantedBy = [ "multi-user.target" ];
      restartTriggers = [
        config.system.build.kernel
        config.system.modulesTree
      ];
      serviceConfig = {
        Type = "oneshot";
        # Only active units are restarted by a switch
        RemainAfterExit = true;
      };
      path = [
        pkgs.coreutils
        config.systemd.package
      ];
      script = ''
        stale=()
        for part in kernel initrd kernel-modules; do
          booted="$(readlink -f "/run/booted-system/$part")"
          current="$(readlink -f "/run/current-system/$part")"
          if [ "$booted" != "$current" ]; then
            stale+=("$part")
          fi
        done

        if [ "''${#stale[@]}" -eq 0 ]; then
          echo "No update, so no reboot needed"
          exit 0
        fi

        # A second deploy inside the delay keeps the reboot already queued
        if systemctl is-active --quiet reboot-if-stale-delayed.timer; then
          echo "Reboot already scheduled."
          exit 0
        fi

        echo "Stale since boot: ''${stale[*]}, rebooting in ${cfg.delay}"
        systemd-run --unit=reboot-if-stale-delayed --on-active=${cfg.delay} \
          systemctl reboot
      '';
    };
  };
}
