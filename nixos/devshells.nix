# Development shells of the repository, exposed by flake.nix as devShells
{
  pkgs,
  pkgs-unstable,
  colmena-cli,
}:
let
  # Make uv use Nix's Python instead of downloading its own
  ciShellEnv = {
    UV_PYTHON = "${pkgs-unstable.python312}/bin/python";
    UV_PYTHON_DOWNLOADS = "never";
  };
in
rec {
  # Shell for the scripts under ci/, in CI and locally: colmena to build
  # and deploy the fleet, and the SBOM tooling
  default = pkgs-unstable.mkShell {
    packages =
      with pkgs-unstable;
      [
        uv
        python312
        jq
        sbomnix
      ]
      # The same colmena as `nix run ./nixos#colmena-cli`
      ++ [ colmena-cli ];

    env = ciShellEnv;
  };

  # Shell for administering the homelab by hand: `nix develop ./nixos#admin`.
  # It extends the CI shell above (so the ci/ scripts run the same) with the
  # tools for every other part of the repository, from the pinned stable nixpkgs.
  admin = pkgs.mkShell {
    inputsFrom = [ default ];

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

      # Cargo
      cargo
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
}
