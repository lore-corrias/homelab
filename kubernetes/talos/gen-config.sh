#!/bin/bash

set -euo pipefail

export CONTROL_PLANE_IP="${1:?Pass the control plane's VLAN 10 IP.}"
export CLUSTER_NAME="${2:?Pass the cluster's name.}"

# Renovate bumps the Talos version at the end of --install-image together with the TalosUpgrade
# (see customManagers in renovate.json5). The schematic ID before it is updated by hand.

sops exec-file secrets.sops.yaml \
  'talosctl gen config \
    "$CLUSTER_NAME" \
    "https://$CONTROL_PLANE_IP:6443" \
    --output-dir clusterconfig \
    --install-image factory.talos.dev/metal-installer-secureboot/a0b486f4d2acbf34d2cc8b8c0d2c02e323ed29830b56f189eaa0e1649878e092:v1.14.9 \
    --with-secrets {} \
    --force'
