#!/usr/bin/env bash

set -euo pipefail
cd "$(dirname "$0")/.."

nix=(nix --extra-experimental-features 'nix-command flakes')
source='./nixos#colmenaHive.nodes.caddy.config.services.caddy.package.src'
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

build_source() {
  local drv
  drv="$("${nix[@]}" eval --raw --no-update-lock-file "$source" \
    --apply "src: (src.overrideAttrs { outputHash = \"$1\"; }).drvPath")" || return
  "${nix[@]}" build --no-link "${drv}^out"
}

# Force regeneration even when the previously declared hash is cached.
if build_source 'sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' 2>"$log"; then
  printf 'Expected a Caddy source hash mismatch.\n' >&2
  exit 1
fi

hash="$(sed -nE '/hash mismatch.*caddy-src-with-plugins-/,+2s/.*got:[[:space:]]+(sha256-[A-Za-z0-9+/]{43}=).*/\1/p' "$log")"
if [[ ! "$hash" =~ ^sha256-[A-Za-z0-9+/]{43}=$ ]]; then
  cat "$log" >&2
  exit 1
fi

# Verify the generated hash before updating the tracked configuration.
build_source "$hash"
sed -i -E "s@(^[[:space:]]*hash = \")[^\"]+(\";)@\1${hash}\2@" \
  nixos/hosts/caddy/caddy.nix
printf 'Caddy plugin hash: %s\n' "$hash"
