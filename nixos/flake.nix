{
  description = "Homelab NixOS fleet";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    colmena = {
      url = "github:zhaofengli/colmena";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    headplane = {
      url = "github:tale/headplane";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    homelab_topology = {
      url = "path:../homelab-topology";
      flake = false;
    };

    nixos_topology_helpers = {
      url = "path:./topology-helpers";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      colmena,
      sops-nix,
      disko,
      headplane,
      homelab_topology,
      nixos_topology_helpers,
      ...
    }:
    let
      system = "x86_64-linux";
      topology = builtins.fromTOML (builtins.readFile "${homelab_topology}/topology.toml");

      specialArgs = {
        homelabTopology = topology;
        topologyHelpers = nixos_topology_helpers.lib topology;
      };

      mkNodeExporter =
        nodePort:
        import ./node-exporter.nix {
          inherit nodePort;
        };

      nodes = {
        caddy = import ./nodes/caddy.nix {
          inherit
            nixpkgs
            sops-nix
            disko
            topology
            mkNodeExporter
            ;
        };

        docker-vm = import ./nodes/docker.nix {
          inherit
            sops-nix
            disko
            topology
            mkNodeExporter
            ;
        };

        forgejo-runner = import ./nodes/forgejo-runner.nix {
          inherit
            nixpkgs
            sops-nix
            topology
            mkNodeExporter
            ;
        };

        headscale = import ./nodes/headscale.nix {
          inherit
            nixpkgs
            sops-nix
            headplane
            topology
            mkNodeExporter
            ;
        };

        gawain = import ./nodes/gawain.nix {
          inherit
            nixpkgs
            sops-nix
            topology
            ;
        };
      };
    in
    {
      colmena = {
        meta = {
          nixpkgs = import nixpkgs { inherit system; };
          inherit specialArgs;
        };

        defaults = {
          imports = [ ./modules/colmena-deploy-access.nix ];
        };
      }
      // nodes;

      colmenaHive = colmena.lib.makeHive self.outputs.colmena;

      packages.${system}.colmena-cli = colmena.packages.${system}.colmena;
    };
}
