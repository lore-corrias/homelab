# Publish NixOS SBOMs to Dependency-Track

Publishes the output of `generate-sboms` with `scripts/dtrack.py publish`. Each
Colmena node is a Dependency-Track project named after the node, under the
`nixos-fleet` collection project. A project version is the store hash of the
node's system output, read from the SBOM root's `nix:output_path`.

Per node:

1. If the latest version already has this hash, the SBOM upload is skipped.
   Otherwise the SBOM is uploaded and the script waits for its analysis.
2. The VEX is always imported, since the nixos-vex feed or
   `nixos/vex/local.openvex.json` may change without the system changing.
3. The version is marked latest, active, and tagged `running`; every other
   active version of the node is deactivated and loses the tag.

Nodes are published in order and the first failure aborts the run. A node
already promoted stays promoted; a version uploaded but not promoted is reused
on the next run.

Scope Dependency-Track notification rules to the `running` tag. Fresh versions
only receive it after their VEX import, so their initial findings do not notify.

The API key belongs to a dedicated team with `BOM_UPLOAD`,
`PROJECT_CREATION_UPLOAD`, `VIEW_PORTFOLIO`, `PORTFOLIO_MANAGEMENT` and
`VULNERABILITY_ANALYSIS`. It is read from `DTRACK_API_KEY`.
