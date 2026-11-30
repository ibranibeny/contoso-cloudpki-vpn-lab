# Contoso Cloud PKI VPN lab

Hands-on workshop: an **Intune-managed iPhone** gets a client certificate from **Microsoft Cloud PKI**, connects with the native **IKEv2/IPsec point-to-site VPN** to an **Azure VPN gateway**, and opens a company portal on **Azure Container Apps** that is reachable only through a **private endpoint** (Azure Private Link). Everything runs in **Indonesia Central** and is deployed with **Bicep** from Azure Cloud Shell.

**Step-by-step guide (animated, click-through):** https://ibranibeny.github.io/contoso-cloudpki-vpn-lab/

## What gets deployed

| Resource | Name | Notes |
|---|---|---|
| Virtual network | `vnet-contoso-hub` 10.70.0.0/16 | DNS servers = 10.70.1.4 (resolver inbound endpoint) |
| VPN gateway | `vgw-contoso-p2s` | VpnGw1AZ, route-based, P2S pool 172.16.201.0/24, IKEv2, Azure certificate auth, custom IPsec policy |
| Public IP | `pip-vgw-contoso-p2s` | Standard, zones 1-3; `vpn.contoso.day` points here (DNS only) |
| DNS Private Resolver | `dnspr-contoso-hub` | Inbound endpoint 10.70.1.4 |
| Private DNS zone | `privatelink.indonesiacentral.azurecontainerapps.io` | Linked to the VNet |
| Container Apps environment | `cae-contoso-portal` | Workload profiles, public network access disabled |
| Container app | `ca-contoso-portal` | Small Python portal (`app/portal.py`) |
| Private endpoint | `pe-cae-contoso-portal` | In `snet-private-endpoints` with an NSG |
| Log Analytics | `log-contoso-cpki-vpn` | Gateway P2S/IKE logs and app logs |

## Quick start (Azure Cloud Shell, Bash)

```bash
git clone https://github.com/ibranibeny/contoso-cloudpki-vpn-lab.git
cd contoso-cloudpki-vpn-lab && chmod +x scripts/*.sh
./scripts/01-deploy-infra.sh            # Bicep deployment, the gateway takes 30-45 min
./scripts/show-outputs.sh               # private endpoint IP, portal FQDN, gateway name
# create the Cloud PKI root + issuing CA in Intune, then:
./scripts/02-add-cloudpki-cas.sh <root.cer> <issuing.cer>   # trust them on the gateway
./scripts/03-vpn-profile-values.sh      # values for the Intune iOS IKEv2 VPN profile
./scripts/06-test-client.sh             # optional: validate the Azure path with strongSwan
./scripts/99-cleanup.sh                 # delete everything
```

The guide walks through every step with screenshots, the Intune profiles for iPhone, the Cloudflare records for `vpn.contoso.day` and `portal.contoso.day`, troubleshooting and revocation.

## Repository layout

| Path | Content |
|---|---|
| `infra/main.bicep`, `infra/main.bicepparam` | Infrastructure as code |
| `app/portal.py` | Contoso Company Portal (Python standard library only) |
| `scripts/` | Cloud Shell helpers used by the guide |
| `index.html`, `assets/` | The GitHub Pages guide |

## Notes

- Lab, not production guidance. Names are fictitious (Contoso). Delete the resources after the session: the VPN gateway is billed per hour.
- Statements in the guide link to Microsoft Learn. Behaviour that Learn doesn't document is marked **PoC** in the guide.
