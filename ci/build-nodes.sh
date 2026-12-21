#!/bin/bash

# Build Colmena nodes with `colmena build`, without deploying them.
# To run it inside the devshell:
# NODE_FILTER=caddy nix develop ./nixos --command ci/build-nodes.sh

set -euo pipefail

# Inputs
: "${NODE_FILTER:?must be a comma-separated list of Colmena nodes}"

# Run from the repository root, whatever the caller's directory is
cd "$(dirname -- "${BASH_SOURCE[0]}")/.."

colmena build \
  --config ./nixos/flake.nix \
  --on "$NODE_FILTER" \
  --eval-node-limit 2 \
  --parallel 2
