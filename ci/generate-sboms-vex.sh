#!/bin/bash

set -euo pipefail

# Variables of inputs passed by the action
: "${NODES_JSON:?must be a JSON array of node names}"
FLAKE_PATH="${FLAKE_PATH:-./nixos}"
SBOM_DIR="${SBOM_DIR:-./sbom-out}"
VULNERABILITY_SOURCE="${VULNERABILITY_SOURCE:-NVD}"

# Directory this script lives in, used to find the helper scripts next to it
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"

# An absolute path inside a git repository is evaluated as a git flake, so
# only tracked files are visible, as in CI
flake_ref="$(realpath "$FLAKE_PATH")"

# Convert the JSON of Colmena nodes to a map
mapfile -t nodes < <(jq --raw-output '.[]' <<<"$NODES_JSON")

# Iterate to generate the SBOM and VEX feed of all nodes
for node in "${nodes[@]}"; do
  # Create a secondary directory per-node where to save the artifacts
  node_dir="$SBOM_DIR/$node"
  install --directory "$node_dir"
  node_ref="$flake_ref#colmenaHive.nodes.\"${node}\".config"

  # Evaluate the node once to get both its system and its VEX feed. The system
  # is normally already in the store from the build or deploy, so building it
  # is only a lookup. The JSON lists the results in the order of the arguments.
  built="$(
    nix build --no-link --json --no-write-lock-file \
      "${node_ref}.system.build.toplevel" \
      "${node_ref}.system.build.vexFeed"
  )"
  system_output="$(jq --exit-status --raw-output '.[0].outputs.out' <<<"$built")"
  vex_feed="$(jq --exit-status --raw-output '.[1].outputs.out' <<<"$built")"

  # Run sbomnix to generate the SBOM
  # sbomnix always writes all three formats: without explicit paths the SPDX
  # and CSV files would land in the current directory.
  sbomnix \
    "${node_ref}.system.build.toplevel" \
    --cdx "$node_dir/sbom.cdx.json" \
    --spdx "$node_dir/sbom.spdx.json" \
    --csv "$node_dir/sbom.csv"

  # Run the python script to convert the VEX feed's format from OpenVEX to CycloneDX
  uv run \
    --no-project "$script_dir/openvex_to_cyclonedx.py" \
    --openvex "$vex_feed" \
    --sbom "$node_dir/sbom.cdx.json" \
    --source "$VULNERABILITY_SOURCE" \
    --expected-system-output "$system_output" \
    --output "$node_dir/vex.cdx.json"

  printf 'Validated SBOM and VEX for %s.\n' "$node"
done
