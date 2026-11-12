{
  sops-nix,
  disko,
  ...
}:
{
  deployment = {
    targetUser = "root";
    targetHost = "llm-vm";
  };

  imports = [
    ./configuration.nix
    disko.nixosModules.disko
    sops-nix.nixosModules.sops
    ./tailscale.nix
  ];
}
