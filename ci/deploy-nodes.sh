#!/bin/bash

# Deploy Colmena nodes with `colmena apply`. Run it inside the devshell:
#   NODE_FILTER=caddy nix develop ./nixos --command ci/deploy-nodes.sh
#
# In CI, NIXOS_DEPLOY_SSH_KEY and NIXOS_KNOWN_HOSTS hold the deploy key and
# the hosts' public keys; the script loads them into a throwaway ssh-agent.
# When run by hand without them, it uses your own SSH agent and known_hosts.

set -euo pipefail

# Inputs. NODE_FILTER is required; the SSH secrets are optional (see above).
: "${NODE_FILTER:?must be a comma-separated list of Colmena nodes}"
NIXOS_DEPLOY_SSH_KEY="${NIXOS_DEPLOY_SSH_KEY:-}"
NIXOS_KNOWN_HOSTS="${NIXOS_KNOWN_HOSTS:-}"

# Run from the repository root, whatever the caller's directory is
cd "$(dirname -- "${BASH_SOURCE[0]}")/.."

if [[ -n "$NIXOS_DEPLOY_SSH_KEY" || -n "$NIXOS_KNOWN_HOSTS" ]]; then
  if [[ -z "$NIXOS_DEPLOY_SSH_KEY" || -z "$NIXOS_KNOWN_HOSTS" ]]; then
    printf '%s\n' 'Set both NIXOS_DEPLOY_SSH_KEY and NIXOS_KNOWN_HOSTS, or neither.' >&2
    exit 1
  fi

  # Appended rather than overwritten, so a local run keeps existing entries
  install --directory --mode=700 "$HOME/.ssh"
  printf '%s\n' "$NIXOS_KNOWN_HOSTS" >>"$HOME/.ssh/known_hosts"
  chmod 600 "$HOME/.ssh/known_hosts"

  # A private agent that holds only the deploy key and stops with the script
  eval "$(ssh-agent -s)" >/dev/null
  trap 'ssh-agent -k >/dev/null' EXIT
  ssh-add - <<<"$NIXOS_DEPLOY_SSH_KEY"
fi

colmena apply \
  --config ./nixos/flake.nix \
  --on "$NODE_FILTER" \
  --parallel 0
