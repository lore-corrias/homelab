{
  nixpkgs,
  sops-nix,
  disko,
  topology,
  mkNodeExporter,
}:
{
  deployment = {
    targetHost = "caddy";
    targetUser = "root";
  };

  imports = [
    (nixpkgs + "/nixos/modules/profiles/qemu-guest.nix")
    (mkNodeExporter topology.monitoring.targets.caddy-node.port)
    ../caddy/configuration.nix
    sops-nix.nixosModules.sops
    disko.nixosModules.disko
    ../caddy/disk-config.nix
  ];
}
