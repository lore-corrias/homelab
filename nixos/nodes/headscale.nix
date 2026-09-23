{
  nixpkgs,
  sops-nix,
  headplane,
  topology,
  mkNodeExporter,
}:
{
  deployment = {
    targetHost = "headscale";
    targetUser = "root";
  };

  imports = [
    (nixpkgs + "/nixos/modules/virtualisation/proxmox-lxc.nix")
    (mkNodeExporter topology.monitoring.targets.headscale-node.port)
    ../headscale/configuration.nix
    sops-nix.nixosModules.sops
    {
      # NixOS 26.05 also ships a Headplane module with incompatible options.
      disabledModules = [ "services/networking/headplane.nix" ];
    }
    headplane.nixosModules.headplane
    {
      nixpkgs.overlays = [ headplane.overlays.default ];
    }
  ];
}
