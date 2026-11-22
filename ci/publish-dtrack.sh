#!/bin/bash

set -euo pipefail

# Variables of inputs passed by the action
: "${NODES_JSON:?must be a JSON array of node names}"
: "${DTRACK_API_KEY:?must be a Dependency-Track API key}"
SBOM_DIR="${SBOM_DIR:-./sbom-out}"
DTRACK_URL="${DTRACK_URL:-https://dependency-track.lorecorrias.dev}"
DTRACK_PARENT="${DTRACK_PARENT:-nixos-fleet}"

# Directory this script lives in, used to find the helper scripts next to it
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"

# Convert the JSON of Colmena nodes to a map
mapfile -t nodes < <(jq --raw-output '.[]' <<<"$NODES_JSON")

# Publish every node, even after one fails, so Dependency-Track matches what
# was deployed as closely as possible; fail at the end if any node failed
failed=()
for node in "${nodes[@]}"; do
  uv run --no-project "$script_dir/dtrack.py" \
    --url "$DTRACK_URL" \
    --parent "$DTRACK_PARENT" \
    --project "$node" \
    --sbom "$SBOM_DIR/$node/sbom.cdx.json" \
    --vex "$SBOM_DIR/$node/vex.cdx.json" || failed+=("$node")
done

if (( ${#failed[@]} > 0 )); then
  printf '::error::Could not publish to Dependency-Track: %s\n' "${failed[*]}"
  exit 1
fi
