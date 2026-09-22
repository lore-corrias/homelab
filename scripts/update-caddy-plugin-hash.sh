#!/usr/bin/env bash

set -euo pipefail

readonly caddy_config="lancelot/nixos-caddy/caddy.nix"
readonly caddy_package="./lancelot/nixos-caddy#nixosConfigurations.nixos-caddy.config.services.caddy.package"
readonly build_log="$(mktemp)"

original_hash="$(sed -nE 's/^      hash = "(sha256-[A-Za-z0-9+/=]+)";$/\1/p' "$caddy_config")"

if [[ -z "$original_hash" || "$original_hash" == *$'\n'* ]]; then
  printf 'Unable to find exactly one Caddy plugin hash in %s.\n' "$caddy_config" >&2
  exit 1
fi

restore_hash() {
  rm -f "$build_log"
  sed -i -E "s|^      hash = lib\.fakeHash;$|      hash = \"${original_hash}\";|" "$caddy_config"
}

trap restore_hash EXIT

sed -i -E 's|^      hash = "sha256-[A-Za-z0-9+/=]+";$|      hash = lib.fakeHash;|' "$caddy_config"

if nix build --no-link --print-build-logs "$caddy_package" 2>&1 | tee "$build_log"; then
  printf 'Expected the Caddy plugin source build to report a fixed-output hash.\n' >&2
  exit 1
fi

if ! grep -q "caddy-src-with-plugins" "$build_log"; then
  printf 'Caddy plugin source build failed without reporting its fixed-output hash.\n' >&2
  exit 1
fi

actual_hash="$(sed -nE 's/^[[:space:]]*got:[[:space:]]*(sha256-[A-Za-z0-9+/=]+)$/\1/p' "$build_log" | tail -n 1)"

if [[ -z "$actual_hash" ]]; then
  printf 'Unable to extract the Caddy plugin source hash from the build output.\n' >&2
  exit 1
fi

sed -i -E "s|^      hash = lib\.fakeHash;$|      hash = \"${actual_hash}\";|" "$caddy_config"
trap - EXIT
rm -f "$build_log"

printf 'Updated Caddy plugin source hash to %s.\n' "$actual_hash"
