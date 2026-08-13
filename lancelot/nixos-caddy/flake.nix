{
  description = "Caddy VM with NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    homelab_topology = {
      url = "path:../../homelab-topology";
      flake = false;
    };

    nixos_auto_upgrade = {
      url = "path:..";
      flake = false;
    };

    nixos_node_exporter = {
      url = "path:..";
      flake = false;
    };
  };

  outputs =
    {
      nixpkgs,
      sops-nix,
      disko,
      homelab_topology,
      nixos_auto_upgrade,
      nixos_node_exporter,
      ...
    }:
    let
      system = "x86_64-linux";
      topology = builtins.fromTOML (builtins.readFile "${homelab_topology}/topology.toml");
    in
    {
      nixosConfigurations.nixos-caddy = nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = {
          homelabTopology = topology;
        };

        modules = [
          (nixpkgs + "/nixos/modules/profiles/qemu-guest.nix")
          (import "${nixos_auto_upgrade}/nixos-auto-upgrade.nix" {
            configuration = "nixos-caddy";
            flakeDirectory = "lancelot/nixos-caddy";
          })
          (import "${nixos_node_exporter}/nixos-node-exporter.nix")
          ./configuration.nix
          sops-nix.nixosModules.sops
          disko.nixosModules.disko
          ./disk-config.nix
        ];
      };
    };
}
