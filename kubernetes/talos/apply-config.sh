#!/usr/bin/env bash

set -euo pipefail

PATCHES_DIR="patches"
CONFIG_DIR="clusterconfig"

SCRIPT_PATH="$(
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
  printf '%s/%s\n' "$PWD" "$(basename -- "${BASH_SOURCE[0]}")"
)"


usage() {
  cat >&2 <<EOF
Usage:
  $0 [--initial] <node=ip> [<node=ip> ...]

Use each node's VLAN 10 address. The common kubelet patch makes Kubernetes
advertise these addresses rather than the Tailscale management addresses.

Examples:

  # First configuration of fresh Talos nodes:
  $0 --initial \
    cp1=192.168.10.200 \
    worker1=192.168.10.201 \
    worker2=192.168.10.202

  # Subsequent configuration updates:
  $0 \
    cp1=192.168.10.200 \
    worker1=192.168.10.201 \
    worker2=192.168.10.202

Without --initial, authentication uses:
  ${CONFIG_DIR}/talosconfig
EOF

  exit 1
}


collect_patches() {
  local dir="$1"

  [[ -d "$dir" ]] || return 0

  while IFS= read -r -d '' patch; do
    PATCHES+=("$patch")
  done < <(
    find "$dir" \
      -maxdepth 1 \
      -type f \
      \( -name '*.yaml' -o -name '*.sops.yaml' \) \
      -print0 |
      sort -z
  )
}


append_quoted() {
  local value="$1"
  local quoted

  printf -v quoted '%q' "$value"
  EXEC_COMMAND+="${quoted} "
}


apply_patch_chain() {
  local node_name="$1"
  local node_ip="$2"
  local base_config="$3"
  local initial="$4"
  shift 4

  local -a resolved=()

  # Arguments before "--" are patches that have already
  # been resolved/decrypted.
  while (( $# > 0 )) && [[ "$1" != "--" ]]; do
    resolved+=("$1")
    shift
  done

  [[ "${1:-}" == "--" ]] || {
    echo "Internal error: missing patch separator" >&2
    return 1
  }

  shift

  local -a pending=("$@")

  #
  # No patches left: apply the resulting configuration.
  #
  if (( ${#pending[@]} == 0 )); then
    local -a args=(
      talosctl
      apply-config
    )

    if [[ "$initial" == "true" ]]; then
      args+=(--insecure)
    else
      args+=(
        --talosconfig
        "${CONFIG_DIR}/talosconfig"
      )
    fi

    args+=(
      --nodes "$node_ip"
      --endpoints "$node_ip"
      --file "$base_config"
    )

    for patch in "${resolved[@]}"; do
      args+=(--config-patch "@${patch}")
    done

    echo
    echo "Applying configuration to ${node_name} (${node_ip})"

    if [[ "$initial" == "true" ]]; then
      echo "Mode: initial (insecure)"
    else
      echo "Mode: authenticated"
    fi

    "${args[@]}"
    return
  fi

  local current="${pending[0]}"
  local -a remaining=("${pending[@]:1}")

  case "$current" in
    *.sops.yaml)
      echo "  decrypt: $current"

      #
      # Nest sops exec-file calls so every decrypted
      # patch stays available until talosctl exits.
      #
      EXEC_COMMAND=""

      append_quoted "$SCRIPT_PATH"
      append_quoted "__patch-chain"
      append_quoted "$node_name"
      append_quoted "$node_ip"
      append_quoted "$base_config"
      append_quoted "$initial"

      for patch in "${resolved[@]}"; do
        append_quoted "$patch"
      done

      # SOPS substitutes {} with the decrypted file path.
      EXEC_COMMAND+='"{}" -- '

      for patch in "${remaining[@]}"; do
        append_quoted "$patch"
      done

      sops exec-file "$current" "$EXEC_COMMAND"
      ;;

    *.yaml)
      echo "  patch:   $current"

      apply_patch_chain \
        "$node_name" \
        "$node_ip" \
        "$base_config" \
        "$initial" \
        "${resolved[@]}" \
        "$current" \
        -- \
        "${remaining[@]}"
      ;;

    *)
      echo "Unsupported patch: $current" >&2
      return 1
      ;;
  esac
}


apply_node() {
  local node_name="$1"
  local node_ip="$2"
  local initial="$3"

  local base_config

  case "$node_name" in
    cp*)
      base_config="${CONFIG_DIR}/controlplane.yaml"
      ;;

    worker*)
      base_config="${CONFIG_DIR}/worker.yaml"
      ;;

    *)
      echo "Cannot determine role for node: $node_name" >&2
      echo "Node names must start with 'cp' or 'worker'." >&2
      return 1
      ;;
  esac

  [[ -f "$base_config" ]] || {
    echo "Missing base configuration: $base_config" >&2
    return 1
  }

  if [[ "$initial" != "true" ]]; then
    [[ -f "${CONFIG_DIR}/talosconfig" ]] || {
      echo "Missing Talos config: ${CONFIG_DIR}/talosconfig" >&2
      return 1
    }
  fi

  PATCHES=()

  # Common patches are applied first.
  collect_patches "${PATCHES_DIR}/common"

  # Node-specific patches are applied afterwards,
  # allowing them to override common settings.
  collect_patches "${PATCHES_DIR}/${node_name}"

  echo
  echo "${node_name} (${node_ip})"
  echo "Base: ${base_config}"

  apply_patch_chain \
    "$node_name" \
    "$node_ip" \
    "$base_config" \
    "$initial" \
    -- \
    "${PATCHES[@]}"
}


#
# Internal entry point used by nested sops exec-file calls.
#
if [[ "${1:-}" == "__patch-chain" ]]; then
  shift
  apply_patch_chain "$@"
  exit
fi


#
# Parse options.
#
INITIAL=false

if [[ "${1:-}" == "--initial" ]]; then
  INITIAL=true
  shift
fi

(( $# > 0 )) || usage


#
# Apply configuration to each specified node.
#
for node in "$@"; do
  [[ "$node" == *=* ]] || {
    echo "Invalid node argument: $node" >&2
    usage
  }

  node_name="${node%%=*}"
  node_ip="${node#*=}"

  [[ -n "$node_name" && -n "$node_ip" ]] || {
    echo "Invalid node argument: $node" >&2
    usage
  }

  apply_node "$node_name" "$node_ip" "$INITIAL"
done
