{
  sops-nix,
  disko,
  ...
}:
{
  deployment = {
    targetUser = "root";
    targetHost = "llm_vm";
  };

  imports = [
    ./configuration.nix
    disko.nixosModules.disko
    sops-nix.nixosModules.sops
  ];
}
