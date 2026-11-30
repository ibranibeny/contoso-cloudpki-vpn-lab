#!/usr/bin/env bash
# Prints the outputs of the infra deployment plus the private endpoint IP.
set -euo pipefail
source "$(dirname "$0")/00-env.sh"
name="${1:-cpki-vpn-infra}"
az deployment group show -g "$RG" -n "$name" --query properties.outputs -o json \
  | jq -r 'to_entries[] | "\(.key)\t\(.value.value)"' | column -t -s $'\t'
nic=$(az deployment group show -g "$RG" -n "$name" --query properties.outputs.privateEndpointNicName.value -o tsv)
pe_ip=$(az network nic show -g "$RG" -n "$nic" --query "ipConfigurations[0].privateIPAddress" -o tsv)
echo "privateEndpointIp       $pe_ip"
echo "$pe_ip" > "$STATE_DIR/pe-ip.txt"
