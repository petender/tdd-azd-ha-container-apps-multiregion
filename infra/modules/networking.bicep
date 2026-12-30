@description('Primary Azure region.')
param location string

@description('Secondary Azure region.')
param secondaryLocation string

@description('Environment name.')
param environment string

@description('Project name.')
param projectName string

@description('Resource tags.')
param tags object

@description('Block PostgreSQL on the old primary after a manual failover.')
param fencePrimaryDatabase bool = false

var fenceRules = fencePrimaryDatabase
  ? [
      {
        name: 'FenceOldPrimary'
        properties: {
          priority: 90
          direction: 'Inbound'
          access: 'Deny'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '5432'
        }
      }
    ]
  : []

// The database VMs have no public IP; NAT gateways give them outbound access to download PostgreSQL.
var natRegions = [
  { suffix: 'pri', location: location }
  { suffix: 'sec', location: secondaryLocation }
]

resource natIps 'Microsoft.Network/publicIPAddresses@2024-05-01' = [
  for region in natRegions: {
    name: 'pip-nat-${region.suffix}-${environment}'
    location: region.location
    tags: tags
    sku: { name: 'Standard' }
    properties: { publicIPAllocationMethod: 'Static' }
  }
]

resource natGateways 'Microsoft.Network/natGateways@2024-05-01' = [
  for (region, i) in natRegions: {
    name: 'nat-db-${region.suffix}-${environment}'
    location: region.location
    tags: tags
    sku: { name: 'Standard' }
    properties: {
      publicIpAddresses: [{ id: natIps[i].id }]
    }
  }
]

// Primary VNet
module vnetPrimary 'br/public:avm/res/network/virtual-network:0.5.0' = {
  name: 'vnet-primary-deploy'
  params: {
    name: 'vnet-${projectName}-${environment}'
    location: location
    tags: tags
    addressPrefixes: [
      '10.0.0.0/16'
    ]
    subnets: [
      {
        name: 'snet-apps-${environment}'
        addressPrefix: '10.0.0.0/23'
        delegation: 'Microsoft.App/environments'
      }
      {
        name: 'snet-db-${environment}'
        addressPrefix: '10.0.2.0/24'
        networkSecurityGroupResourceId: nsgPrimary.outputs.resourceId
        natGatewayResourceId: natGateways[0].id
      }
      {
        name: 'snet-pe-${environment}'
        addressPrefix: '10.0.3.0/24'
      }
    ]
  }
}

// Secondary VNet
module vnetSecondary 'br/public:avm/res/network/virtual-network:0.5.0' = {
  name: 'vnet-secondary-deploy'
  params: {
    name: 'vnet-${projectName}-sec-${environment}'
    location: secondaryLocation
    tags: tags
    addressPrefixes: [
      '10.1.0.0/16'
    ]
    subnets: [
      {
        name: 'snet-apps-sec-${environment}'
        addressPrefix: '10.1.0.0/23'
        delegation: 'Microsoft.App/environments'
      }
      {
        name: 'snet-db-sec-${environment}'
        addressPrefix: '10.1.2.0/24'
        networkSecurityGroupResourceId: nsgSecondary.outputs.resourceId
        natGatewayResourceId: natGateways[1].id
      }
      {
        name: 'snet-pe-sec-${environment}'
        addressPrefix: '10.1.3.0/24'
      }
    ]
  }
}

resource primaryNetwork 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: 'vnet-${projectName}-${environment}'
  dependsOn: [vnetPrimary]
}

resource secondaryNetwork 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: 'vnet-${projectName}-sec-${environment}'
  dependsOn: [vnetSecondary]
}

resource primaryToSecondary 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: primaryNetwork
  name: 'primary-to-secondary'
  dependsOn: [vnetSecondary]
  properties: {
    remoteVirtualNetwork: { id: secondaryNetwork.id }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: false
    allowGatewayTransit: false
    useRemoteGateways: false
  }
}

resource secondaryToPrimary 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: secondaryNetwork
  name: 'secondary-to-primary'
  dependsOn: [primaryToSecondary]
  properties: {
    remoteVirtualNetwork: { id: primaryNetwork.id }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: false
    allowGatewayTransit: false
    useRemoteGateways: false
  }
}

// Primary NSG (restrict PostgreSQL access to the app and replication subnets)
module nsgPrimary 'br/public:avm/res/network/network-security-group:0.5.0' = {
  name: 'nsg-primary-deploy'
  params: {
    name: 'nsg-pgsql-${environment}'
    location: location
    tags: tags
    securityRules: concat(fenceRules, [
      {
        name: 'AllowPostgreSQLFromApps'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefixes: [
            '10.0.0.0/23'
            '10.1.0.0/23'
            '10.1.2.0/24'
          ]
          sourcePortRange: '*'
          destinationAddressPrefix: '10.0.2.0/24'
          destinationPortRange: '5432'
        }
      }
      {
        name: 'DenyAllInbound'
        properties: {
          priority: 4096
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ])
  }
}

// Secondary NSG
module nsgSecondary 'br/public:avm/res/network/network-security-group:0.5.0' = {
  name: 'nsg-secondary-deploy'
  params: {
    name: 'nsg-pgsql-sec-${environment}'
    location: secondaryLocation
    tags: tags
    securityRules: [
      {
        name: 'AllowPostgreSQLFromApps'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefixes: [
            '10.0.0.0/23'
            '10.1.0.0/23'
            '10.0.2.0/24'
          ]
          sourcePortRange: '*'
          destinationAddressPrefix: '10.1.2.0/24'
          destinationPortRange: '5432'
        }
      }
      {
        name: 'DenyAllInbound'
        properties: {
          priority: 4096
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

// Outputs
output primaryDbNsgName string = nsgPrimary.outputs.name
output primaryVnetId string = vnetPrimary.outputs.resourceId
output primaryAppsSubnetId string = vnetPrimary.outputs.subnetResourceIds[0]
output primaryDbSubnetId string = vnetPrimary.outputs.subnetResourceIds[1]
output primaryPeSubnetId string = vnetPrimary.outputs.subnetResourceIds[2]
output secondaryVnetId string = vnetSecondary.outputs.resourceId
output secondaryAppsSubnetId string = vnetSecondary.outputs.subnetResourceIds[0]
output secondaryDbSubnetId string = vnetSecondary.outputs.subnetResourceIds[1]
output secondaryPeSubnetId string = vnetSecondary.outputs.subnetResourceIds[2]
