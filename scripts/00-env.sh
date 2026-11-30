# Shared settings for the lab scripts. Source it: source scripts/00-env.sh
export RG="${RG:-rg-contoso-cpki-vpn}"
export LOCATION="${LOCATION:-indonesiacentral}"
export PREFIX="${PREFIX:-contoso}"
export GW="${GW:-vgw-${PREFIX}-p2s}"
export APP="${APP:-ca-${PREFIX}-portal}"
export ENV_NAME="${ENV_NAME:-cae-${PREFIX}-portal}"
export LAB_DIR="${LAB_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
export STATE_DIR="${STATE_DIR:-$LAB_DIR/.state}"
mkdir -p "$STATE_DIR"

# Writes infra parameters as JSON from the files in .state/ (CAs, revoked, custom domain)
write_params() {
  local cas='[]' revoked='[]'
  [ -f "$STATE_DIR/p2s-cas.json" ] && cas=$(cat "$STATE_DIR/p2s-cas.json")
  [ -f "$STATE_DIR/p2s-revoked.json" ] && revoked=$(cat "$STATE_DIR/p2s-revoked.json")
  jq -n --arg loc "$LOCATION" --arg prefix "$PREFIX" \
        --argjson cas "$cas" --argjson revoked "$revoked" \
        --arg domain "${PORTAL_DOMAIN:-}" --arg pfx "${PORTAL_PFX_B64:-}" --arg pw "${PORTAL_PFX_PASSWORD:-}" '{
    "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#",
    contentVersion: "1.0.0.0",
    parameters: {
      location: {value: $loc}, prefix: {value: $prefix},
      p2sTrustedCas: {value: $cas}, p2sRevokedCertificates: {value: $revoked},
      portalCustomDomain: {value: $domain},
      portalCertificatePfxBase64: {value: $pfx}, portalCertificatePassword: {value: $pw}
    }}' > "$STATE_DIR/params.json"
}

deploy() { # deploy <deployment-name> [extra az args]
  local name="$1"; shift
  write_params
  az deployment group create -g "$RG" -n "$name" \
    --template-file "$LAB_DIR/infra/main.bicep" \
    --parameters @"$STATE_DIR/params.json" "$@"
}
