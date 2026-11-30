#!/usr/bin/env bash
# Optional - publish the portal as https://portal.contoso.day for iPhone users.
# Needs: a PFX for the host name (for example from Let's Encrypt, DNS-01 on Cloudflare)
#        and two Cloudflare records (DNS only): TXT asuid.portal and A portal -> private endpoint IP.
# Usage: PORTAL_PFX_PASSWORD='...' scripts/05-bind-portal-domain.sh portal.contoso.day portal.pfx
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
[ $# -eq 2 ] || { echo "usage: PORTAL_PFX_PASSWORD=... $0 <host name> <pfx file>"; exit 1; }
export PORTAL_DOMAIN="$1"
export PORTAL_PFX_B64; PORTAL_PFX_B64=$(base64 -w0 "$2")
: "${PORTAL_PFX_PASSWORD:?set PORTAL_PFX_PASSWORD}"
verify=$(az containerapp show -g "$RG" -n "$APP" --query properties.customDomainVerificationId -o tsv)
nic=$(az network private-endpoint show -g "$RG" -n "pe-$ENV_NAME" --query "networkInterfaces[0].id" -o tsv)
peip=$(az network nic show --ids "$nic" --query "ipConfigurations[0].privateIPAddress" -o tsv)
host="${PORTAL_DOMAIN%%.*}"
echo "Cloudflare records (Proxy status: DNS only):"
echo "  TXT  asuid.$host  $verify"
echo "  A    $host        $peip"
echo "Checking public DNS for the TXT record..."
dig +short TXT "asuid.$PORTAL_DOMAIN" @1.1.1.1 | grep -q "$verify" || { echo "TXT asuid.$PORTAL_DOMAIN not found yet. Add it, wait a minute, run again."; exit 2; }
deploy cpki-vpn-domain -o none
az containerapp hostname list -g "$RG" -n "$APP" -o table
