{
  nixpkgs,
  sops-nix,
  topology,
}:
{
  # Important: Oracle machine is arm
  nixpkgs.hostPlatform = "aarch64-linux";

  deployment = {
    targetHost = "gawain";
    targetUser = "root";
    # This is because the Colmena apply command is usually ran from an amd machine,
    # so it's necessary to have the nixos configuration built on the remote arm machine
    buildOnTarget = true;
  };

  imports = [
    ../gawain/configuration.nix
    sops-nix.nixosModules.sops
  ];
}
