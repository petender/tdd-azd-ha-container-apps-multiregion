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

@description('Unique suffix for naming.')
param uniqueSuffix string

// ACR naming (alphanumeric only, max 50 chars)
var acrName = 'cr${replace(projectName, '-', '')}${take(replace(environment, '-', ''), 3)}${take(uniqueSuffix, 6)}'

module containerRegistry 'br/public:avm/res/container-registry/registry:0.6.0' = {
  name: '${acrName}-deploy'
  params: {
    name: acrName
    location: location
    tags: tags
    acrSku: 'Premium'
    acrAdminUserEnabled: false
    exportPolicyStatus: 'enabled'
    replications: [
      {
        name: secondaryLocation
        location: secondaryLocation
        tags: tags
      }
    ]
    networkRuleBypassOptions: 'AzureServices'
  }
}

// Outputs
output registryId string = containerRegistry.outputs.resourceId
output registryName string = containerRegistry.outputs.name
output loginServer string = containerRegistry.outputs.loginServer
