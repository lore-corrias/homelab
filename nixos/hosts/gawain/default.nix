{
  nixpkgs,
  sops-nix,
  ...
}:
{
  # Important: Oracle machine is arm
  nixpkgs.hostPlatform = "aarch64-linux";

  deployment = {
    targetHost = "gawain";
    targetUser = "root";
  };

  imports = [
    ./configuration.nix
    ./sops.nix
    ./tailscale.nix
    sops-nix.nixosModules.sops
  ];
}
