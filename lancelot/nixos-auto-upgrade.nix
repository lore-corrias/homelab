{
  configuration,
  flakeDirectory,
}:
{
  system.autoUpgrade = {
    enable = true;
    flake = "git+https://git.lorecorrias.dev/lore-corrias/homelab.git?ref=main&dir=${flakeDirectory}#${configuration}";
    operation = "switch";

    # Apply only the lock file reviewed and merged into main.
    upgrade = false;

    dates = "04:00";
    randomizedDelaySec = "1h";
    fixedRandomDelay = true;
    allowReboot = false;
  };
}
