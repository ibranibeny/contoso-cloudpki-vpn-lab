#!/usr/bin/env bash
# Step 1 - Deploy network, DNS, VPN gateway (P2S IKEv2 + certificate auth) and the
# private Container Apps portal into Indonesia Central. The gateway takes 30-45 min.
set -euo pipefail
source "$(dirname "$0")/00-env.sh"

az group create -n "$RG" -l "$LOCATION" --tags workload=cloudpki-vpn-lab -o none
echo "Resource group $RG ready in $LOCATION. Starting deployment..."
deploy cpki-vpn-infra --no-wait
echo "Deployment 'cpki-vpn-infra' started. Watch it in the portal (Resource group > Deployments) or run:"
echo "  az deployment group wait -g $RG -n cpki-vpn-infra --created && scripts/show-outputs.sh"
