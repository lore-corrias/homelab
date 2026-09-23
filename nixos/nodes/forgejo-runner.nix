{
  nixpkgs,
  sops-nix,
  topology,
  mkNodeExporter,
}:
{
  deployment = {
    targetHost = "forgejo-runner";
    targetUser = "root";
  };

  imports = [
    (nixpkgs + "/nixos/modules/virtualisation/proxmox-lxc.nix")
    (mkNodeExporter topology.monitoring.targets.forgejo-runner-node.port)
    ../forgejo-runner/configuration.nix
    sops-nix.nixosModules.sops
  ];
}
