#!/bin/bash

set -euo pipefail

# Variables of inputs passed by the action
: "${NODES_JSON:?must be a JSON array of node names}"
: "${DTRACK_API_KEY:?must be a Dependency-Track API key}"
SBOM_DIR="${SBOM_DIR:-./sbom-out}"
DTRACK_URL="${DTRACK_URL:-https://dependency-track.lorecorrias.dev}"
DTRACK_PARENT="${DTRACK_PARENT:-nixos-fleet}"
FAIL_ON="${FAIL_ON:-CRITICAL}"

# Directory this script lives in, used to find the helper scripts next to it
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"

# Convert the JSON of Colmena nodes to a map
mapfile -t nodes < <(jq --raw-output '.[]' <<<"$NODES_JSON")

# Publish every node, even after one fails, so Dependency-Track matches what
# was deployed. dtrack.py exits 3 when a node has untriaged findings at or
# above FAIL_ON, and 1 when publishing itself failed
vulnerable=()
failed=()
for node in "${nodes[@]}"; do
  status=0
  uv run --no-project "$script_dir/dtrack.py" \
    --url "$DTRACK_URL" \
    --parent "$DTRACK_PARENT" \
    --project "$node" \
    --sbom "$SBOM_DIR/$node/sbom.cdx.json" \
    --vex "$SBOM_DIR/$node/vex.cdx.json" \
    --fail-on "$FAIL_ON" || status=$?

  case "$status" in
    0) ;;
    3) vulnerable+=("$node") ;;
    *) failed+=("$node") ;;
  esac
done

if (( ${#failed[@]} > 0 )); then
  printf '::error::Could not publish to Dependency-Track: %s\n' "${failed[*]}"
fi
if (( ${#vulnerable[@]} > 0 )); then
  printf '::error::Untriaged %s or higher findings in: %s\n' "$FAIL_ON" "${vulnerable[*]}"
fi
if (( ${#failed[@]} + ${#vulnerable[@]} > 0 )); then
  exit 1
fi
