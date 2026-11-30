#!/usr/bin/env bash
# Deletes everything the lab created in Azure. Intune and Cloud PKI objects are separate.
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
az group delete -n "${RG}-testclient" --yes --no-wait 2>/dev/null || true
az group delete -n "$RG" --yes --no-wait
echo "Deletion of $RG (and the optional test client group) started."
