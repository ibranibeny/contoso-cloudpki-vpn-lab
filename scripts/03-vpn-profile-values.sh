#!/usr/bin/env bash
# Step 3 - Read the values the Intune iOS VPN profile needs.
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
cd "$STATE_DIR"
url=$(az network vnet-gateway vpn-client generate -g "$RG" -n "$GW" -o tsv)
curl -fsSL "$url" -o vpnclient.zip
rm -rf vpnclient
# The package is built on Windows: unzip warns about backslash separators (exit code 1) but extracts correctly.
unzip -q vpnclient.zip -d vpnclient || [ $? -eq 1 ]
server=$(grep -oP '(?<=<VpnServer>)[^<]+' vpnclient/Generic/VpnSettings.xml)
pip=$(az network public-ip show -g "$RG" -n "pip-vgw-${PREFIX}-p2s" --query ipAddress -o tsv)
routes=$(grep -oP '(?<=<Route>)[^<]+' vpnclient/Generic/VpnSettings.xml | paste -sd, - || true)
echo "$server" > vpn-server.txt
cat <<OUT

Intune > Devices > Configuration > Create > iOS/iPadOS > Templates > VPN
  Connection type ........ IKEv2
  VPN server address ..... vpn.contoso.day   (Cloudflare CNAME -> $server)
                           or $server directly
  Remote identifier ...... $server
  Authentication method .. Certificates (Cloud PKI SCEP profile)
Gateway public IP ........ $pip
Routes pushed to clients . ${routes:-VNet address space}
Server root(s) in Generic/ (VpnServerRoot.cer*), install on test clients only:
$(for c in vpnclient/Generic/VpnServerRoot.cer*; do printf '  %s: ' "${c##*/}"; openssl x509 -inform der -in "$c" -noout -subject 2>/dev/null || openssl x509 -in "$c" -noout -subject; done)
OUT
