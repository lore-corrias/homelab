{
  sops-nix,
  disko,
  ...
}:
{
  deployment = {
    targetHost = "docker-vm";
    targetUser = "root";
  };

  imports = [
    ./configuration.nix
    sops-nix.nixosModules.sops
    disko.nixosModules.disko
    ./disk-config.nix
  ];
}
