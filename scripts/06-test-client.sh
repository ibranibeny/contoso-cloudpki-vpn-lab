#!/usr/bin/env bash
# Lab 7 - Validate the Azure side without an iPhone.
# A temporary Ubuntu VM runs strongSwan with the same IKEv2/IPsec policy as the gateway,
# authenticates with a short-lived TEST certificate, then checks DNS (10.70.1.4) and HTTPS
# to the portal through the tunnel. Client settings follow the Microsoft Learn strongSwan
# example (leftauth=pubkey, rightid=%<VpnServer>), with the custom IPsec policy.
#   ./scripts/06-test-client.sh prepare   test certificates + trust the test root on the gateway (gateway update, 15-30 min)
#   ./scripts/06-test-client.sh run       test VM + strongSwan checks (after the gateway update has finished)
#   ./scripts/06-test-client.sh cleanup   remove the test root from the gateway and delete the test VM
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
TRG="${TRG:-${RG}-testclient}"; VM="${VM:-vm-${PREFIX}-ikev2-test}"; TROOT="lab-test-root"
W="$STATE_DIR/testclient"; mkdir -p "$W"
CAS="$STATE_DIR/p2s-cas.json"

case "${1:-}" in
prepare)
  # Short-lived test PKI. Lab only: it proves the Azure path; Cloud PKI itself is proven from the iPhone.
  if [ ! -f "$W/client.crt" ]; then
    openssl req -x509 -newkey rsa:3072 -sha384 -days 3 -nodes -subj "/CN=Contoso Lab Test Root" \
      -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" \
      -keyout "$W/root.key" -out "$W/root.crt" 2>/dev/null
    openssl req -newkey rsa:2048 -nodes -subj "/CN=ikev2-test-client" -keyout "$W/client.key" -out "$W/client.csr" 2>/dev/null
    printf 'basicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=clientAuth\nsubjectAltName=DNS:ikev2-test-client\n' > "$W/ext.cnf"
    openssl x509 -req -in "$W/client.csr" -CA "$W/root.crt" -CAkey "$W/root.key" -CAcreateserial \
      -days 2 -sha256 -extfile "$W/ext.cnf" -out "$W/client.crt" 2>/dev/null
  fi
  data=$(openssl x509 -in "$W/root.crt" -outform der | base64 -w0)
  cur='[]'; [ -f "$CAS" ] && cur=$(cat "$CAS")
  echo "$cur" | jq --arg n "$TROOT" --arg d "$data" '[.[] | select(.name != $n)] + [{name: $n, publicCertData: $d}]' > "$CAS"
  deploy cpki-vpn-testroot --no-wait
  echo "Gateway update started. Check progress with:"
  echo "  az deployment group show -g $RG -n cpki-vpn-testroot --query properties.provisioningState -o tsv"
  exit 0 ;;
cleanup)
  if [ -f "$CAS" ]; then jq --arg n "$TROOT" '[.[] | select(.name != $n)]' "$CAS" > "$CAS.tmp" && mv "$CAS.tmp" "$CAS"; fi
  deploy cpki-vpn-testroot-removed --no-wait
  az group delete -n "$TRG" --yes --no-wait 2>/dev/null || true
  echo "Cleanup started: test root removed from $GW (deployment cpki-vpn-testroot-removed), $TRG deleting."
  exit 0 ;;
run) ;;
*) echo "usage: $0 prepare|run|cleanup"; exit 1 ;;
esac

[ -f "$STATE_DIR/vpn-server.txt" ] || "$(dirname "$0")/03-vpn-profile-values.sh" >/dev/null
SERVER=$(cat "$STATE_DIR/vpn-server.txt")
FQDN=$(az containerapp show -g "$RG" -n "$APP" --query properties.configuration.ingress.fqdn -o tsv)
echo "Gateway: $SERVER"; echo "Portal default name: $FQDN"

# 1. Test VM in its own resource group and VNet: no inbound rules, outbound through a Standard public IP.
if ! az vm show -g "$TRG" -n "$VM" -o none 2>/dev/null; then
  az group create -n "$TRG" -l "$LOCATION" -o none
  az vm create -g "$TRG" -n "$VM" --image Ubuntu2404 --size "${TEST_VM_SIZE:-Standard_D2as_v5}" \
    --admin-username azureuser --generate-ssh-keys --public-ip-sku Standard --nsg-rule NONE \
    --vnet-name vnet-ikev2-test --vnet-address-prefix 10.99.0.0/24 \
    --subnet snet-test --subnet-address-prefix 10.99.0.0/27 -o none
fi

# 2. Gateway server root(s) from the VPN client package: Generic/VpnServerRoot.cer or VpnServerRoot.cer_0, _1 ... (DER or PEM).
SRVROOTS=""
for c in "$STATE_DIR"/vpnclient/Generic/VpnServerRoot.cer*; do
  [ -f "$c" ] || continue
  SRVROOTS="$SRVROOTS $( (openssl x509 -inform der -in "$c" 2>/dev/null || openssl x509 -in "$c") | base64 -w0)"
done

cat > "$W/remote.sh" <<REMOTE
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get -qq update >/dev/null
apt-get -qq install -y strongswan strongswan-pki libstrongswan-extra-plugins dnsutils curl >/dev/null
echo '$(base64 -w0 "$W/client.crt")' | base64 -d > /etc/ipsec.d/certs/client.crt
echo '$(base64 -w0 "$W/client.key")' | base64 -d > /etc/ipsec.d/private/client.key
chmod -R go-rwx /etc/ipsec.d/private /etc/ipsec.d/certs
i=0; for b in $SRVROOTS; do echo "\$b" | base64 -d > /etc/ipsec.d/cacerts/VpnServerRoot\$i.pem; i=\$((i+1)); done
cp /etc/ssl/certs/DigiCert_Global_Root_G2.pem /etc/ssl/certs/DigiCert_Global_Root_CA.pem /etc/ipsec.d/cacerts/ 2>/dev/null || true
cat > /etc/ipsec.conf <<'EOC'
config setup
    charondebug="ike 2, cfg 2"
conn azure
    keyexchange=ikev2
    type=tunnel
    left=%any
    leftauth=pubkey
    leftcert=client.crt
    leftid="CN=ikev2-test-client"
    leftsourceip=%config4
    leftdns=%config4
    right=$SERVER
    rightid=%$SERVER
    rightauth=pubkey
    rightsubnet=10.70.0.0/16
    ike=aes256-sha384-ecp384!
    esp=aes256-sha256-ecp384!
    auto=add
EOC
echo ': RSA client.key' > /etc/ipsec.secrets
ipsec restart >/dev/null; sleep 4
ipsec up azure > /tmp/up.log 2>&1 || true
echo "== IKE_AUTH and configuration payload"
grep -E "selected proposal|authentication of|CPRP|virtual IP|installing DNS|established successfully|NO_PROPOSAL|AUTHENTICATION_FAILED|failed|attribute|DNS" /tmp/up.log | sed 's/^.*\] //' | head -24
echo "== Child SA"; ipsec statusall azure | grep -E "INSTALLED|===|ESTABLISHED" | sed 's/^ *//' | head -6
echo "== DNS: $FQDN via 10.70.1.4"
IP=\$(dig +short @10.70.1.4 $FQDN | tail -1); echo "answer: \${IP:-none}"
echo "== HTTPS through the tunnel"
curl -sS -m 20 --resolve $FQDN:443:\$IP https://$FQDN/api/whoami || echo "curl failed"
echo; echo "== Public path, outside the tunnel (expect blocked)"
curl -sS -m 20 -o /dev/null -w "HTTP %{http_code}\n" https://$FQDN/ 2>&1 || echo "blocked: connection closed (public network access disabled)"
ipsec down azure >/dev/null 2>&1 || true
REMOTE

echo "Running strongSwan checks on $VM ..."
az vm run-command invoke -g "$TRG" -n "$VM" --command-id RunShellScript --scripts @"$W/remote.sh" \
  --query "value[0].message" -o tsv | tee "$W/result.txt"
echo; echo "Saved to $W/result.txt. When done: ./scripts/06-test-client.sh cleanup"
