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
      }
      {
        name: 'snet-pe-sec-${environment}'
        addressPrefix: '10.1.3.0/24'
      }
    ]
  }
}

// Primary NSG (restrict PostgreSQL access to Container Apps subnet)
module nsgPrimary 'br/public:avm/res/network/network-security-group:0.5.0' = {
  name: 'nsg-primary-deploy'
  params: {
    name: 'nsg-pgsql-${environment}'
    location: location
    tags: tags
    securityRules: [
      {
        name: 'AllowPostgreSQLFromApps'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '10.0.0.0/23'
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
    ]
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
          sourceAddressPrefix: '10.1.0.0/23'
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
output primaryVnetId string = vnetPrimary.outputs.resourceId
output primaryAppsSubnetId string = vnetPrimary.outputs.subnetResourceIds[0]
output primaryDbSubnetId string = vnetPrimary.outputs.subnetResourceIds[1]
output primaryPeSubnetId string = vnetPrimary.outputs.subnetResourceIds[2]
output secondaryVnetId string = vnetSecondary.outputs.resourceId
output secondaryAppsSubnetId string = vnetSecondary.outputs.subnetResourceIds[0]
output secondaryDbSubnetId string = vnetSecondary.outputs.subnetResourceIds[1]
output secondaryPeSubnetId string = vnetSecondary.outputs.subnetResourceIds[2]
