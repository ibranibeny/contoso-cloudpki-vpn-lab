#!/usr/bin/env bash
# Step 2 - Trust the Cloud PKI CAs on the VPN gateway.
# Usage: scripts/02-add-cloudpki-cas.sh <root-ca.cer|https-url> <issuing-ca.cer|https-url>
# Accepts DER or PEM files, or the CA certificate URL shown in Intune (Cloud PKI > CA > Properties).
# Microsoft Learn: upload the root first, then the intermediate (issuing) CA.
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
[ $# -eq 2 ] || { echo "usage: $0 <root-ca> <issuing-ca>"; exit 1; }

to_b64() {
  local src="$1" tmp; tmp=$(mktemp)
  if [[ "$src" =~ ^https?:// ]]; then curl -fsSL "$src" -o "$tmp"; else cp "$src" "$tmp"; fi
  if grep -q "BEGIN CERTIFICATE" "$tmp" 2>/dev/null; then
    openssl x509 -in "$tmp" -outform der -out "$tmp.der"
  else
    openssl x509 -inform der -in "$tmp" -outform der -out "$tmp.der"
  fi
  openssl x509 -inform der -in "$tmp.der" -noout -subject -issuer -enddate -fingerprint -sha1 >&2
  echo "---" >&2
  base64 -w0 "$tmp.der"
}

ROOT_B64=$(to_b64 "$1")
ISSUING_B64=$(to_b64 "$2")
jq -n --arg r "$ROOT_B64" --arg i "$ISSUING_B64" \
  '[{name:"CloudPKI-Root-CA", publicCertData:$r}, {name:"CloudPKI-Issuing-CA", publicCertData:$i}]' \
  > "$STATE_DIR/p2s-cas.json"
echo "Updating the gateway with 2 trusted CAs (takes a few minutes)..."
deploy cpki-vpn-cas -o none
az network vnet-gateway show -g "$RG" -n "$GW" \
  --query "vpnClientConfiguration.vpnClientRootCertificates[].name" -o tsv
