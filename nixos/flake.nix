{
  description = "Homelab NixOS fleet";

  inputs = {
    # ================ NIX PACKAGES VERSION ================
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    # ================ COLMENA TOOLS ================
    # To manage the hosts' fleet
    colmena = {
      url = "github:zhaofengli/colmena/v0.6.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # To decrypt secrets onto the deployed systems
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # To partition VMs on their first installation
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ================ HOSTS SERVICES ================
    # In the future, these would be better under each host declaration
    headplane = {
      url = "github:tale/headplane/v0.8.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ================ SBOM and VULN ANALYSIS ================
    # Imports the custom VEX feed from datosh to flag false positives
    nixos-vex = {
      url = "github:datosh/nixos-vex";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ================ TOPOLOGY ================
    # Define the topology path and the nix with the helpers
    homelab_topology = {
      url = "path:../homelab-topology";
      flake = false;
    };

    nixos_topology_helpers = {
      url = "path:./topology-helpers";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ================ CI DEVSHELL ================
    # Unstable packages used by the CI's devshell
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    {
      self,
      nixpkgs,
      colmena,
      sops-nix,
      disko,
      headplane,
      nixos-vex,
      homelab_topology,
      nixos_topology_helpers,
      nixpkgs-unstable,
      ...
    }:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;
      pkgs-unstable = nixpkgs-unstable.legacyPackages.${system};

      # Every TOML file in homelab-topology owns distinct top-level keys, so a
      # shallow merge rebuilds the whole topology. Overlaps abort evaluation
      # instead of letting a later file silently override an earlier one.
      topologyFiles = lib.attrNames (
        lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".toml" name) (
          builtins.readDir homelab_topology
        )
      );
      topology = lib.foldl' (
        merged: file:
        let
          content = builtins.fromTOML (builtins.readFile "${homelab_topology}/${file}");
          overlaps = lib.intersectLists (lib.attrNames merged) (lib.attrNames content);
        in
        if overlaps != [ ] then
          throw "homelab-topology/${file} redefines: ${lib.concatStringsSep ", " overlaps}"
        else
          merged // content
      ) { } topologyFiles;

      specialArgs = {
        homelabTopology = topology;
        topologyHelpers = nixos_topology_helpers.lib topology;
        pkgs-unstable = import nixpkgs-unstable {
          system = "x86_64-linux";
          config = {
            allowUnfree = true;
            # Only used by llm_vm's ollama-cuda: compiling the CUDA kernels for
            # its RTX 4050 (Ada, compute capability 8.9) alone, instead of every
            # GPU generation, keeps the build within reach of the CI runner
            cudaCapabilities = [ "8.9" ];
          };
        };
      };

      mkNodeExporter =
        nodePort:
        import ./node-exporter.nix {
          inherit nodePort;
        };

      managedNodeNames = lib.attrNames (
        lib.filterAttrs (_: host: host.colmena_managed or false) topology.hosts
      );

      mkNode =
        name:
        import (./hosts + "/${name}") {
          inherit
            nixpkgs
            sops-nix
            disko
            headplane
            topology
            mkNodeExporter
            ;
        };

      nodes = lib.genAttrs managedNodeNames mkNode;

      # Make uv use Nix's Python instead of downloading its own
      ciShellEnv = {
        UV_PYTHON = "${pkgs-unstable.python312}/bin/python";
        UV_PYTHON_DOWNLOADS = "never";
      };

    in
    {
      colmena = {
        meta = {
          nixpkgs = import nixpkgs { inherit system; };
          inherit specialArgs;
        };

        defaults = {
          imports = [
            ./modules/colmena-deploy-access.nix
            ./modules/cleanup.nix
            ./modules/container-cleanup.nix
            ./modules/reboot-if-stale.nix
            nixos-vex.nixosModules.default
            (import ./modules/local-vex.nix {
              baseline = "${nixos-vex}/vex/baseline.openvex.json";
            })
          ];
        };
      }
      // nodes;

      colmenaHive = colmena.lib.makeHive self.outputs.colmena;

      # The hive's nodes are NixOS systems: exposed for tools that expect them,
      # such as `nixos-anywhere --flake ./nixos#<node>` for the first install
      nixosConfigurations = self.outputs.colmenaHive.nodes;

      # Shell for the scripts under ci/, in CI and locally: colmena to build
      # and deploy the fleet, and the SBOM tooling
      devShells.x86_64-linux.default = pkgs-unstable.mkShell {
        packages =
          with pkgs-unstable;
          [
            uv
            python312
            jq
            sbomnix
          ]
          # The same colmena as `nix run ./nixos#colmena-cli`
          ++ [ self.packages.${system}.colmena-cli ];

        env = ciShellEnv;
      };

      # Shell for administering the homelab by hand: `nix develop ./nixos#admin`.
      # It extends the CI shell above (so the ci/ scripts run the same) with the
      # tools for every other part of the repository, from the pinned stable nixpkgs.
      devShells.x86_64-linux.admin =
        let
          pkgs = nixpkgs.legacyPackages.${system};
          ciShell = self.devShells.${system}.default;
        in
        pkgs.mkShell {
          inputsFrom = [ ciShell ];

          packages = with pkgs; [
            # OpenTofu, tofu/lancelot
            opentofu

            # Secrets: SOPS-encrypted files, age keys and scripts/check-sops-encryption.sh,
            # which expects the jq-style (Python) yq
            sops
            age
            ssh-to-age
            yq

            # NixOS fleet: first installs and the binary cache
            nixos-anywhere
            attic-client

            # Ansible: ansible/zero, ansible/gawain, ansible/router
            ansible
            ansible-navigator
            ansible-lint

            # Talos, Kubernetes and Flux: keep these within a minor of the versions
            # in kubernetes/infrastructure/tuppr/upgrades/ and the flux2 action
            # in flux-ci.yml, taking them from pkgs-unstable if stable falls behind
            talosctl
            kubectl
            fluxcd
            kubernetes-helm
            kompose
            pluto
            kubeconform

            # Renovatebot's CLI
            renovate
          ];

          # inputsFrom does not carry over the CI shell's env
          env = ciShellEnv;

          # kubernetes/talos/gen-config.sh writes the talosconfig into clusterconfig/
          # (gitignored), and apply-config.sh reads it from there
          shellHook = ''
            repo_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
            if [ -z "''${TALOSCONFIG:-}" ] && [ -n "$repo_root" ] \
              && [ -f "$repo_root/kubernetes/talos/clusterconfig/talosconfig" ]; then
              export TALOSCONFIG="$repo_root/kubernetes/talos/clusterconfig/talosconfig"
            fi
            unset repo_root
          '';
        };

      packages.${system}.colmena-cli = colmena.packages.${system}.colmena;
    };
}
