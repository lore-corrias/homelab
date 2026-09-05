#!/bin/bash

set -euo pipefail

export CONTROL_PLANE_IP="${1:?Pass the control plane's VLAN 10 IP.}"
export CLUSTER_NAME="${2:?Pass the cluster's name.}"

sops exec-file secrets.sops.yaml \
  'talosctl gen config \
    "$CLUSTER_NAME" \
    "https://$CONTROL_PLANE_IP:6443" \
    --output-dir clusterconfig \
    --install-image factory.talos.dev/installer/ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515:v1.13.7 \
    --with-secrets {} \
    --force'
