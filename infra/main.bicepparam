using 'main.bicep'

// First run: leave p2sTrustedCas empty. After you create the Cloud PKI CAs,
// run scripts/03-add-cloudpki-cas.sh (it fills this list for you).
param location = 'indonesiacentral'
param prefix = 'contoso'
param vpnGatewaySku = 'VpnGw1AZ'
param vpnClientAddressPool = '172.16.201.0/24'
param p2sTrustedCas = []
param useCustomIpsecPolicy = true
