// -----------------------------------------------------------------------------
// Contoso Cloud PKI VPN lab
// iPhone (Cloud PKI certificate) --IKEv2/IPsec P2S--> Azure VPN Gateway
//   --> VNet (DNS Private Resolver) --> Private Endpoint --> Azure Container Apps
// Region: Indonesia Central (indonesiacentral) by default.
// -----------------------------------------------------------------------------
targetScope = 'resourceGroup'

@description('Azure region for every resource.')
param location string = resourceGroup().location

@description('Short prefix used in every resource name.')
@maxLength(12)
param prefix string = 'contoso'

@description('Address space of the hub virtual network.')
param vnetAddressPrefix string = '10.70.0.0/16'

@description('GatewaySubnet. Microsoft Learn recommends /27 or larger.')
param gatewaySubnetPrefix string = '10.70.0.0/27'

@description('Subnet delegated to the DNS Private Resolver inbound endpoint (/28 to /24).')
param dnsInboundSubnetPrefix string = '10.70.1.0/28'

@description('Static IP of the DNS Private Resolver inbound endpoint. It is also set as the VNet DNS server, so P2S clients receive it.')
param dnsInboundIp string = '10.70.1.4'

@description('Subnet for private endpoints.')
param privateEndpointSubnetPrefix string = '10.70.2.0/24'

@description('Address pool handed to P2S VPN clients. Must not overlap the VNet or any client network (home Wi-Fi, carrier).')
param vpnClientAddressPool string = '172.16.201.0/24'

@description('VPN gateway SKU. New gateways must use an availability-zone (AZ) SKU.')
@allowed([
  'VpnGw1AZ'
  'VpnGw2AZ'
  'VpnGw3AZ'
  'VpnGw4AZ'
  'VpnGw5AZ'
])
param vpnGatewaySku string = 'VpnGw1AZ'

@description('Trusted CAs for P2S certificate authentication, in this order: Cloud PKI root CA, then Cloud PKI issuing CA. Each item: { name: string, publicCertData: Base64 DER without BEGIN/END lines }.')
param p2sTrustedCas array = []

@description('Client certificates the gateway must refuse: [{ name, thumbprint }]. The gateway does not read the Cloud PKI CRL.')
param p2sRevokedCertificates array = []

@description('Apply the hardened IKEv2/IPsec policy for P2S (AES256, SHA384/SHA256, ECP384 + PFS). Match it in the Intune iOS VPN profile.')
param useCustomIpsecPolicy bool = true

@description('Container image for the company portal (stdlib Python, no registry needed).')
param containerImage string = 'mcr.microsoft.com/azurelinux/base/python:3.12'

@description('Optional custom host name for the portal, for example portal.contoso.day. Leave empty on the first run.')
param portalCustomDomain string = ''

@description('PFX (Base64) for portalCustomDomain. Required only when portalCustomDomain is set.')
@secure()
param portalCertificatePfxBase64 string = ''

@description('Password of the PFX.')
@secure()
param portalCertificatePassword string = ''

param tags object = {
  workload: 'cloudpki-vpn-lab'
  environment: 'demo'
}

var vpnGatewayGeneration = vpnGatewaySku == 'VpnGw1AZ' ? 'Generation1' : 'Generation2'
var acaPrivateDnsZoneName = 'privatelink.${location}.azurecontainerapps.io'
var useCustomDomain = !empty(portalCustomDomain)

// Trusted CAs for point-to-site: root first, then the issuing (intermediate) CA.
var p2sRootCertificates = [
  for ca in p2sTrustedCas: {
    name: ca.name
    properties: {
      publicCertData: ca.publicCertData
    }
  }
]
var p2sRevokedList = [
  for revoked in p2sRevokedCertificates: {
    name: revoked.name
    properties: {
      thumbprint: revoked.thumbprint
    }
  }
]

// ---------------------------------------------------------------- monitoring
resource law 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${prefix}-cpki-vpn'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

// ---------------------------------------------------------------- network
resource nsgPrivateEndpoints 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-snet-private-endpoints'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'Allow-P2S-Clients-Web'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: vpnClientAddressPool
          sourcePortRange: '*'
          destinationAddressPrefix: privateEndpointSubnetPrefix
          destinationPortRanges: [
            '80'
            '443'
          ]
        }
      }
      {
        name: 'Allow-VNet-Web'
        properties: {
          priority: 110
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: vnetAddressPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: privateEndpointSubnetPrefix
          destinationPortRanges: [
            '80'
            '443'
          ]
        }
      }
      {
        name: 'Deny-All-Other-Inbound'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-${prefix}-hub'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnetAddressPrefix
      ]
    }
    // P2S clients receive the VNet DNS servers. Azure-provided DNS (168.63.129.16)
    // is not reachable from a VPN client, so point the VNet at the resolver.
    dhcpOptions: {
      dnsServers: [
        dnsInboundIp
      ]
    }
    subnets: [
      {
        name: 'GatewaySubnet'
        properties: {
          addressPrefix: gatewaySubnetPrefix
        }
      }
      {
        name: 'snet-dns-inbound'
        properties: {
          addressPrefix: dnsInboundSubnetPrefix
          delegations: [
            {
              name: 'Microsoft.Network.dnsResolvers'
              properties: {
                serviceName: 'Microsoft.Network/dnsResolvers'
              }
            }
          ]
        }
      }
      {
        name: 'snet-private-endpoints'
        properties: {
          addressPrefix: privateEndpointSubnetPrefix
          networkSecurityGroup: {
            id: nsgPrivateEndpoints.id
          }
          privateEndpointNetworkPolicies: 'Enabled'
        }
      }
    ]
  }
}

// ---------------------------------------------------------------- DNS
resource resolver 'Microsoft.Network/dnsResolvers@2022-07-01' = {
  name: 'dnspr-${prefix}-hub'
  location: location
  tags: tags
  properties: {
    virtualNetwork: {
      id: vnet.id
    }
  }
}

resource resolverInbound 'Microsoft.Network/dnsResolvers/inboundEndpoints@2022-07-01' = {
  parent: resolver
  name: 'in-p2s-clients'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        subnet: {
          id: '${vnet.id}/subnets/snet-dns-inbound'
        }
        privateIpAllocationMethod: 'Static'
        privateIpAddress: dnsInboundIp
      }
    ]
  }
}

resource acaZone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: acaPrivateDnsZoneName
  location: 'global'
  tags: tags
}

resource acaZoneLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  parent: acaZone
  name: 'link-${vnet.name}'
  location: 'global'
  tags: tags
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

// ---------------------------------------------------------------- Container Apps
resource cae 'Microsoft.App/managedEnvironments@2025-07-01' = {
  name: 'cae-${prefix}-portal'
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: law.properties.customerId
        sharedKey: law.listKeys().primarySharedKey
      }
    }
    workloadProfiles: [
      {
        name: 'Consumption'
        workloadProfileType: 'Consumption'
      }
    ]
    // Private endpoints need public network access disabled (Microsoft Learn).
    publicNetworkAccess: 'Disabled'
  }
}

resource portalCertificate 'Microsoft.App/managedEnvironments/certificates@2025-07-01' = if (useCustomDomain) {
  parent: cae
  name: 'cert-portal'
  location: location
  tags: tags
  properties: {
    value: portalCertificatePfxBase64
    password: portalCertificatePassword
  }
}

resource portal 'Microsoft.App/containerApps@2025-07-01' = {
  name: 'ca-${prefix}-portal'
  location: location
  tags: tags
  properties: {
    environmentId: cae.id
    workloadProfileName: 'Consumption'
    configuration: {
      activeRevisionsMode: 'Single'
      ingress: {
        external: true
        targetPort: 8080
        transport: 'auto'
        allowInsecure: false
        customDomains: useCustomDomain
          ? [
              {
                name: portalCustomDomain
                certificateId: portalCertificate.id
                bindingType: 'SniEnabled'
              }
            ]
          : []
      }
    }
    template: {
      containers: [
        {
          name: 'portal'
          image: containerImage
          command: [
            'python3'
            '-c'
          ]
          args: [
            loadTextContent('../app/portal.py')
          ]
          env: [
            {
              name: 'PORTAL_REGION'
              value: location
            }
            {
              name: 'VPN_CLIENT_POOL'
              value: vpnClientAddressPool
            }
          ]
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          probes: [
            {
              type: 'Readiness'
              httpGet: {
                path: '/healthz'
                port: 8080
              }
              periodSeconds: 10
            }
            {
              type: 'Liveness'
              httpGet: {
                path: '/healthz'
                port: 8080
              }
              periodSeconds: 30
            }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 2
      }
    }
  }
}

resource privateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: 'pe-${cae.name}'
  location: location
  tags: tags
  properties: {
    subnet: {
      id: '${vnet.id}/subnets/snet-private-endpoints'
    }
    customNetworkInterfaceName: 'nic-pe-${cae.name}'
    privateLinkServiceConnections: [
      {
        name: 'plsc-${cae.name}'
        properties: {
          privateLinkServiceId: cae.id
          groupIds: [
            'managedEnvironments'
          ]
        }
      }
    ]
  }
}

resource privateEndpointDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: privateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'containerapps'
        properties: {
          privateDnsZoneId: acaZone.id
        }
      }
    ]
  }
}

// ---------------------------------------------------------------- VPN gateway (P2S, IKEv2, certificate)
resource gatewayPip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-vgw-${prefix}-p2s'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  zones: [
    '1'
    '2'
    '3'
  ]
  properties: {
    publicIPAllocationMethod: 'Static'
    publicIPAddressVersion: 'IPv4'
  }
}

resource vpnGateway 'Microsoft.Network/virtualNetworkGateways@2024-05-01' = {
  name: 'vgw-${prefix}-p2s'
  location: location
  tags: tags
  properties: union({
    gatewayType: 'Vpn'
    vpnType: 'RouteBased'
    vpnGatewayGeneration: vpnGatewayGeneration
    sku: {
      name: vpnGatewaySku
      tier: vpnGatewaySku
    }
    activeActive: false
    enableBgp: false
    ipConfigurations: [
      {
        name: 'default'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: '${vnet.id}/subnets/GatewaySubnet'
          }
          publicIPAddress: {
            id: gatewayPip.id
          }
        }
      }
    ]
  }, empty(p2sTrustedCas) ? {} : {
    // Point-to-site is switched on once the Cloud PKI CAs are known (Lab 3).
    vpnClientConfiguration: {
      vpnClientAddressPool: {
        addressPrefixes: [
          vpnClientAddressPool
        ]
      }
      vpnClientProtocols: [
        'IkeV2'
      ]
      vpnAuthenticationTypes: [
        'Certificate'
      ]
      vpnClientRootCertificates: p2sRootCertificates
      vpnClientRevokedCertificates: p2sRevokedList
      vpnClientIpsecPolicies: useCustomIpsecPolicy
        ? [
            {
              ikeEncryption: 'AES256'
              ikeIntegrity: 'SHA384'
              dhGroup: 'ECP384'
              ipsecEncryption: 'AES256'
              ipsecIntegrity: 'SHA256'
              pfsGroup: 'ECP384'
              saLifeTimeSeconds: 28800
              saDataSizeKilobytes: 102400000
            }
          ]
        : []
    }
  })
}

resource vpnGatewayDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'to-${law.name}'
  scope: vpnGateway
  properties: {
    workspaceId: law.id
    logs: [
      {
        category: 'GatewayDiagnosticLog'
        enabled: true
      }
      {
        category: 'TunnelDiagnosticLog'
        enabled: true
      }
      {
        category: 'RouteDiagnosticLog'
        enabled: true
      }
      {
        category: 'IKEDiagnosticLog'
        enabled: true
      }
      {
        category: 'P2SDiagnosticLog'
        enabled: true
      }
    ]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

// ---------------------------------------------------------------- outputs
output vpnGatewayName string = vpnGateway.name
output vpnGatewayPublicIp string = gatewayPip.properties.ipAddress
output vpnClientAddressPool string = vpnClientAddressPool
output dnsResolverInboundIp string = dnsInboundIp
// The private endpoint IP is read after deployment (scripts/show-outputs.sh) from its NIC.
output privateEndpointNicName string = 'nic-pe-${cae.name}'
output portalFqdn string = portal.properties.configuration.ingress.fqdn
output portalCustomDomainVerificationId string = portal.properties.customDomainVerificationId
output environmentDefaultDomain string = cae.properties.defaultDomain
output acaPrivateDnsZone string = acaZone.name
output logAnalyticsWorkspace string = law.name
