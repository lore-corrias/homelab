{
  sops-nix,
  disko,
  topology,
  mkNodeExporter,
  ...
}:
{
  deployment = {
    targetHost = "docker-vm";
    targetUser = "root";
  };

  imports = [
    (mkNodeExporter topology.monitoring.targets.docker-vm-node.port)
    ./configuration.nix
    sops-nix.nixosModules.sops
    disko.nixosModules.disko
    ./disk-config.nix
  ];
}
