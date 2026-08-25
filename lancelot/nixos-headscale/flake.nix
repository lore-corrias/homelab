{
  description = "Headscale LXC container with NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    headplane = {
      url = "github:tale/headplane";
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

    nixos_topology_helpers = {
      url = "path:../topology-helpers";
      flake = true;
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      sops-nix,
      headplane,
      homelab_topology,
      nixos_auto_upgrade,
      nixos_node_exporter,
      nixos_topology_helpers,
      ...
    }:
    let
      system = "x86_64-linux";
      topology = builtins.fromTOML (builtins.readFile "${homelab_topology}/topology.toml");
    in
    {
      nixosConfigurations.nixos-headscale = nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = {
          homelabTopology = topology;
          topologyHelpers = nixos_topology_helpers.lib topology;
        };

        modules = [
          (nixpkgs + "/nixos/modules/virtualisation/proxmox-lxc.nix")
          (import "${nixos_auto_upgrade}/nixos-auto-upgrade.nix" {
            configuration = "nixos-headscale";
            flakeDirectory = "lancelot/nixos-headscale";
          })
          (import "${nixos_node_exporter}/nixos-node-exporter.nix" {
            nodePort = topology.monitoring.targets.headscale-node.port;
          })
          ./configuration.nix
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
      };
    };
}
