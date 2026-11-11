# NixOS SBOM and CycloneDX VEX generation

The fleet imports `nixos-vex.nixosModules.default` through the shared Colmena
defaults in `nixos/flake.nix`. Its revision is pinned in `nixos/flake.lock`.
This action builds each selected node's `config.system.build.vexFeed` and
generates its runtime CycloneDX SBOM from the same configuration. It converts
the generated OpenVEX using `scripts/openvex_to_cyclonedx.py` and the matching
SBOM. sbomnix comes from the fleet flake's `sbomnix` input, which tracks upstream
releases: Nixpkgs 26.05 ships 1.7.6, which loses the version of every
`__structuredAttrs` derivation. The converter runs through `uv` from the fleet's
pinned Nixpkgs input.

Inputs:

- `nodes`: JSON array of node names. The calling workflow builds these nodes
  before invoking the action.
- `flake-path`: repository-local fleet flake, defaulting to `./nixos`.
- `output-directory`: artifact directory.
- `vulnerability-source`: Dependency-Track finding source, defaulting to `NVD`.
  It must match the source of the findings the VEX will be applied to.

Artifacts:

```text
flake.lock
<node>/
  sbom.cdx.json
  vex.cdx.json
```

Generation fails if the SBOM root's `nix:output_path` does not match the selected
node's system output. A failed predicate follows nixos-vex's default behavior:
its assessments are dropped and warnings appear during host evaluation.
The converted VEX records the locked feed revision and input hashes.

Both calling workflows upload the generated files from this directory, including
partial results on generation failures. Changes to this action, the converter,
or the PR workflow refresh all locally built nodes, even when their system
derivations have not changed. The PR workflow also compares VEX feed derivations
so feed-only changes refresh the affected nodes.

For Dependency-Track, import `sbom.cdx.json` as the complete inventory and apply
`vex.cdx.json` through its VEX import after the SBOM has been analyzed.

## Build one node's feed locally

From the repository root:

```sh
nix build \
  ./nixos#colmenaHive.nodes.headscale.config.system.build.vexFeed \
  --out-link headscale.openvex.json
```

The generated OpenVEX and matching SBOM can be passed to
`scripts/openvex_to_cyclonedx.py` for Dependency-Track conversion.

The pinned feed targets x86_64 nixos-unstable; the fleet's 26.05 configurations
and ARM node are outside that upstream assessment scope. Evaluating the feed does
not establish that every retained assessment is valid for those targets. The
existing workflows select locally built nodes, excluding build-on-target nodes.
