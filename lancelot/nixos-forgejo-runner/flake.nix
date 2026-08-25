{
  description = "Forgejo Runner in NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    sops-nix = {
      url = "github:Mic92/sops-nix";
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
      nixosConfigurations.nixos-forgejo-runner = nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = {
          homelabTopology = topology;
        };

        modules = [
          (nixpkgs + "/nixos/modules/virtualisation/proxmox-lxc.nix")
          (import "${nixos_auto_upgrade}/nixos-auto-upgrade.nix" {
            configuration = "nixos-forgejo-runner";
            flakeDirectory = "lancelot/nixos-fogejo-runner";
          })
          (import "${nixos_node_exporter}/nixos-node-exporter.nix" {
            nodePort = topology.monitoring.targets.forgejo-runner-node.port;
          })
          ./configuration.nix
          sops-nix.nixosModules.sops
        ];
      };
    };
}
