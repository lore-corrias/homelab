#!/bin/bash

# Work out which Colmena nodes changed since BASE_SHA and print three lists:
#
#   deploy_filter  nodes whose system changed, wherever they are built
#                  (comma-separated, for colmena --on)
#   build_filter   the same, limited to nodes built on the CI runner
#   sbom_nodes     nodes built on the CI runner whose system or VEX feed
#                  changed (JSON array, for the SBOM scripts)
#
# The lists go to $GITHUB_OUTPUT in CI, or to stdout when run by hand.

set -euo pipefail

# Variables of inputs passed by the action
BASE_SHA="${BASE_SHA:-}"
output="${GITHUB_OUTPUT:-/dev/stdout}"

# Directory this script lives in, used to find the helper scripts next to it
cd "$(dirname -- "${BASH_SOURCE[0]}")/.."

# Without a usable base commit every node counts as changed
if [[ -z "$BASE_SHA" || "$BASE_SHA" =~ ^0+$ ]]; then
  printf '%s\n' 'No base revision; selecting the full fleet.' >&2
  BASE_SHA=""
elif ! git cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null; then
  printf '%s\n' "Base revision $BASE_SHA is not in the history; selecting the full fleet." >&2
  BASE_SHA=""
fi

# Check out the base next to the current tree to evaluate its nodes
if [[ -n "$BASE_SHA" ]]; then
  base_dir="$(mktemp -d)"
  trap 'git worktree remove --force "$base_dir" >/dev/null 2>&1 || true' EXIT
  git worktree add --detach "$base_dir" "$BASE_SHA" >/dev/null 2>&1
fi

# When the files that shape the SBOM and VEX output changed, every SBOM is
# regenerated even though no system changed. Only these two: other CI files
# (the workflow, the deploy and publish scripts) cannot change the output, and
# a sbomnix bump changes flake.lock, which already counts as a node change.
# Regenerating means downloading every node's closure, llm_vm's CUDA stack
# included, so keep this list short.
refresh_sboms=false
if [[ -n "$BASE_SHA" ]] && ! git diff --quiet "$BASE_SHA" HEAD -- \
  ci/generate-sboms-vex.sh ci/openvex_to_cyclonedx.py; then
  refresh_sboms=true
  printf '%s\n' 'SBOM/VEX generation changed; refreshing every SBOM.' >&2
fi

# Per node: is it built on the CI runner, and which derivations make up its
# system and its VEX feed.
node_info="nodes: name: let config = nodes.\${name}.config; in {
  local = !(config.deployment.buildOnTarget or false);
  system = config.system.build.toplevel.drvPath;
  vex = config.system.build.vexFeed.drvPath;
}"

deploy_nodes=()
build_nodes=()
sbom_nodes=()

# Map the JSON of Colmena nodes into a bash array
mapfile -t nodes < <(
  nix eval --json ./nixos#colmenaHive.nodes --apply builtins.attrNames |
    jq --raw-output '.[]'
)
for node in "${nodes[@]}"; do
  current="$(
    nix eval --json ./nixos#colmenaHive.nodes \
      --apply "nodes: ($node_info) nodes \"$node\""
  )"
  local_build="$(jq --raw-output '.local' <<<"$current")"

  # A node that is new, or that the base cannot evaluate, has changed
  system_changed=true
  vex_changed=true
  if [[ -n "$BASE_SHA" ]] && base="$(
    nix eval --json "$base_dir/nixos#colmenaHive.nodes" \
      --apply "nodes: ($node_info) nodes \"$node\"" 2>/dev/null
  )"; then
    [[ "$(jq '.system' <<<"$current")" == "$(jq '.system' <<<"$base")" ]] && system_changed=false
    [[ "$(jq '.vex' <<<"$current")" == "$(jq '.vex' <<<"$base")" ]] && vex_changed=false
  fi

  if [[ "$system_changed" == true ]]; then
    deploy_nodes+=("$node")
    [[ "$local_build" == true ]] && build_nodes+=("$node")
  fi
  if [[ "$local_build" == true ]] &&
    [[ "$system_changed" == true || "$vex_changed" == true || "$refresh_sboms" == true ]]; then
    sbom_nodes+=("$node")
  fi
done

printf 'Deploy: %s\n' "${deploy_nodes[*]:-none}" >&2
printf 'Build:  %s\n' "${build_nodes[*]:-none}" >&2
printf 'SBOM:   %s\n' "${sbom_nodes[*]:-none}" >&2
{
  printf 'deploy_filter=%s\n' "$(IFS=,; printf '%s' "${deploy_nodes[*]}")"
  printf 'build_filter=%s\n' "$(IFS=,; printf '%s' "${build_nodes[*]}")"
  printf 'sbom_nodes=%s\n' "$(jq --null-input --compact-output '$ARGS.positional' --args "${sbom_nodes[@]}")"
} >>"$output"
