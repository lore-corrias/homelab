{
  homelabTopology,
  ...
}:
let
  maintenance = homelabTopology.maintenance;
in
{
  nix = {
    gc = {
      # Automatically run the garbage collector at a specific time
      automatic = true;
      # When to run the GC
      dates = "weekly";
      # Delete generations older than `max_generations_age`
      options = "--delete-older-than ${maintenance.nix.max_generations_age}";
    };

    # Deduplicate identical files in the store
    optimise.automatic = true;

    settings = {
      # The GC starts when free space drops below `min-free` and stops at `max-free`
      min-free = maintenance.nix.min_free;
      max-free = maintenance.nix.max_free;
    };
  };

  # Limit the size of journald logs
  services.journald.settings.Journal.SystemMaxUse = maintenance.general.journal_size_limit;

  # Limit the number of entries in the bootloader
  boot.loader = {
    # systemd-boot
    systemd-boot.configurationLimit = maintenance.nix.bootloader_limit;

    # GRUB
    grub.configurationLimit = maintenance.nix.bootloader_limit;

    # extlinux-compatible loaders
    generic-extlinux-compatible.configurationLimit = maintenance.nix.bootloader_limit;
  };
}
