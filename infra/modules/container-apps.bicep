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

@description('Primary apps subnet resource ID.')
param primaryAppsSubnetId string

@description('Secondary apps subnet resource ID.')
param secondaryAppsSubnetId string

@description('Primary Log Analytics workspace resource ID.')
param primaryLogAnalyticsId string

@description('Secondary Log Analytics workspace resource ID.')
param secondaryLogAnalyticsId string

@description('Primary Application Insights connection string.')
param primaryAppInsightsConnectionString string

@description('Secondary Application Insights connection string.')
param secondaryAppInsightsConnectionString string

@description('Container registry name.')
param containerRegistryName string

@description('Key Vault name.')
param keyVaultName string

@description('PostgreSQL connection string for both apps.')
@secure()
param postgresConnectionString string

var postgresSecrets = {
  secureList: [
    { name: 'postgres-connection', value: postgresConnectionString }
  ]
}

var databaseEnv = [
  { name: 'POSTGRESQL_CONNECTION_STRING', secretRef: 'postgres-connection' }
  { name: 'INITIALIZE_DATABASE', value: 'true' }
]

// Role definition IDs
var acrPullRoleId = '7f951dda-4ed3-4680-a7ca-43fe172d538d'
var keyVaultSecretsUserRoleId = '4633458b-17de-408a-b874-0445c86b69e6'

// Primary Container Apps Environment
module caePrimary 'br/public:avm/res/app/managed-environment:0.8.0' = {
  name: 'cae-primary-deploy'
  params: {
    name: 'cae-${projectName}-${environment}'
    location: location
    tags: tags
    logAnalyticsWorkspaceResourceId: primaryLogAnalyticsId
    infrastructureSubnetId: primaryAppsSubnetId
    internal: false
    zoneRedundant: false
  }
}

// Secondary Container Apps Environment
module caeSecondary 'br/public:avm/res/app/managed-environment:0.8.0' = {
  name: 'cae-secondary-deploy'
  params: {
    name: 'cae-${projectName}-sec-${environment}'
    location: secondaryLocation
    tags: tags
    logAnalyticsWorkspaceResourceId: secondaryLogAnalyticsId
    infrastructureSubnetId: secondaryAppsSubnetId
    internal: false
    zoneRedundant: false
  }
}

// Reference existing ACR
resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' existing = {
  name: containerRegistryName
}

// Primary Container App (name max 32 chars)
module caPrimary 'br/public:avm/res/app/container-app:0.11.0' = {
  name: 'ca-primary-deploy'
  params: {
    name: 'ca-haca-${take(replace(environment, '-', ''), 10)}'
    location: location
    tags: union(tags, { 'azd-service-name': 'web-primary' })
    environmentResourceId: caePrimary.outputs.resourceId
    secrets: postgresSecrets
    managedIdentities: {
      systemAssigned: true
    }
    registries: [
      {
        server: acr.properties.loginServer
        identity: 'system'
      }
    ]
    containers: [
      {
        name: 'ha-webapp'
        image: 'mcr.microsoft.com/dotnet/samples:aspnetapp'
        resources: {
          cpu: '0.5'
          memory: '1Gi'
        }
        env: concat(databaseEnv, [
          {
            name: 'ASPNETCORE_ENVIRONMENT'
            value: 'Production'
          }
          {
            name: 'AZURE_REGION'
            value: location
          }
          {
            name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
            value: primaryAppInsightsConnectionString
          }
          {
            name: 'KeyVault__Endpoint'
            value: 'https://${keyVaultName}${az.environment().suffixes.keyvaultDns}'
          }
        ])
      }
    ]
    scaleMinReplicas: 1
    scaleMaxReplicas: 10
    scaleRules: [
      {
        name: 'http-scale'
        http: {
          metadata: {
            concurrentRequests: '50'
          }
        }
      }
    ]
    ingressExternal: true
    ingressTargetPort: 8080
    ingressTransport: 'auto'
  }
}

// Secondary Container App (name max 32 chars)
module caSecondary 'br/public:avm/res/app/container-app:0.11.0' = {
  name: 'ca-secondary-deploy'
  params: {
    name: 'ca-haca-sec-${take(replace(environment, '-', ''), 8)}'
    location: secondaryLocation
    tags: union(tags, { 'azd-service-name': 'web-secondary' })
    environmentResourceId: caeSecondary.outputs.resourceId
    secrets: postgresSecrets
    managedIdentities: {
      systemAssigned: true
    }
    registries: [
      {
        server: acr.properties.loginServer
        identity: 'system'
      }
    ]
    containers: [
      {
        name: 'ha-webapp'
        image: 'mcr.microsoft.com/dotnet/samples:aspnetapp'
        resources: {
          cpu: '0.5'
          memory: '1Gi'
        }
        env: concat(databaseEnv, [
          {
            name: 'ASPNETCORE_ENVIRONMENT'
            value: 'Production'
          }
          {
            name: 'AZURE_REGION'
            value: secondaryLocation
          }
          {
            name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
            value: secondaryAppInsightsConnectionString
          }
          {
            name: 'KeyVault__Endpoint'
            value: 'https://${keyVaultName}${az.environment().suffixes.keyvaultDns}'
          }
        ])
      }
    ]
    scaleMinReplicas: 0
    scaleMaxReplicas: 10
    scaleRules: [
      {
        name: 'http-scale'
        http: {
          metadata: {
            concurrentRequests: '50'
          }
        }
      }
    ]
    ingressExternal: true
    ingressTargetPort: 8080
    ingressTransport: 'auto'
  }
}

// Container App names for deterministic role assignment GUIDs
var primaryCaName = 'ca-${projectName}-${environment}'
var secondaryCaName = 'ca-${projectName}-sec-${environment}'

// ACR Pull role assignment for primary Container App
resource primaryAcrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(acr.id, primaryCaName, acrPullRoleId)
  scope: acr
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: caPrimary.outputs.systemAssignedMIPrincipalId
    principalType: 'ServicePrincipal'
  }
}

// ACR Pull role assignment for secondary Container App
resource secondaryAcrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(acr.id, secondaryCaName, acrPullRoleId)
  scope: acr
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: caSecondary.outputs.systemAssignedMIPrincipalId
    principalType: 'ServicePrincipal'
  }
}

// Reference existing Key Vault for least-privilege role assignment scope
resource kv 'Microsoft.KeyVault/vaults@2024-11-01' existing = {
  name: keyVaultName}

// Key Vault Secrets User role for primary Container App
resource primaryKvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVaultName, primaryCaName, keyVaultSecretsUserRoleId)
  scope: kv
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', keyVaultSecretsUserRoleId)
    principalId: caPrimary.outputs.systemAssignedMIPrincipalId
    principalType: 'ServicePrincipal'
  }
}

// Key Vault Secrets User role for secondary Container App
resource secondaryKvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVaultName, secondaryCaName, keyVaultSecretsUserRoleId)
  scope: kv
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', keyVaultSecretsUserRoleId)
    principalId: caSecondary.outputs.systemAssignedMIPrincipalId
    principalType: 'ServicePrincipal'
  }
}

// Outputs
output primaryContainerAppFqdn string = caPrimary.outputs.fqdn
output secondaryContainerAppFqdn string = caSecondary.outputs.fqdn
output primaryContainerAppId string = caPrimary.outputs.resourceId
output secondaryContainerAppId string = caSecondary.outputs.resourceId
