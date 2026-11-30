#!/usr/bin/env bash
# Block one client certificate on the gateway by thumbprint.
# The gateway does not check the Cloud PKI CRL, so revoke in Intune AND add the thumbprint here.
# Usage: scripts/04-revoke-client-cert.sh <name> <sha1-thumbprint>
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
[ $# -eq 2 ] || { echo "usage: $0 <name> <thumbprint>"; exit 1; }
thumb=$(echo "$2" | tr -d ': ' | tr '[:lower:]' '[:upper:]')
file="$STATE_DIR/p2s-revoked.json"; [ -f "$file" ] || echo '[]' > "$file"
jq --arg n "$1" --arg t "$thumb" '. + [{name:$n, thumbprint:$t}] | unique_by(.thumbprint)' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
deploy cpki-vpn-revoke -o none
az network vnet-gateway show -g "$RG" -n "$GW" --query "vpnClientConfiguration.vpnClientRevokedCertificates[].{name:name,thumbprint:thumbprint}" -o table
