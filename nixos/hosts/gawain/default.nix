{
  nixpkgs,
  sops-nix,
  topology,
  mkNodeExporter,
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
    # Scraped from this same host, so its port stays closed in the firewall
    (mkNodeExporter topology.monitoring.targets.gawain-node.port)
    ./configuration.nix
    ./sops.nix
    ./tailscale.nix
    sops-nix.nixosModules.sops
  ];
}
