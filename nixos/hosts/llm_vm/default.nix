{
  sops-nix,
  disko,
  topology,
  mkNodeExporter,
  ...
}:
{
  deployment = {
    targetUser = "root";
    targetHost = "llm-vm";
  };

  imports = [
    (mkNodeExporter topology.monitoring.targets.llm-vm-node.port)
    ./configuration.nix
    disko.nixosModules.disko
    sops-nix.nixosModules.sops
    ./tailscale.nix
  ];
}
