@description('Azure region.')
param location string

@description('Environment name.')
param environment string

@description('Resource tags.')
param tags object

@description('Unique suffix for naming.')
param uniqueSuffix string

@description('Principal ID of the deploying user.')
param principalId string

// Key Vault naming (max 24 chars, no consecutive hyphens)
var kvName = 'kv-haca-${take(replace(environment, '-', ''), 3)}${take(uniqueSuffix, 6)}'

// Role definition IDs
var keyVaultAdminRoleId = '00482a5a-887f-4fb3-b363-3b7fe8e74483'

module keyVault 'br/public:avm/res/key-vault/vault:0.11.0' = {
  name: '${kvName}-deploy'
  params: {
    name: kvName
    location: location
    tags: tags
    enableRbacAuthorization: true
    enablePurgeProtection: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
    sku: 'standard'
    networkAcls: {
      defaultAction: 'Allow'
      bypass: 'AzureServices'
    }
  }
}

// Reference the deployed Key Vault for role assignment scope
resource kv 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: kvName
  dependsOn: [keyVault]
}

// Deployer data plane access
resource deployerKvRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(principalId)) {
  name: guid(kvName, principalId, keyVaultAdminRoleId)
  scope: kv
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', keyVaultAdminRoleId)
    principalId: principalId
    principalType: 'User'
  }
}

// Outputs
output keyVaultId string = keyVault.outputs.resourceId
output keyVaultName string = keyVault.outputs.name
output keyVaultUri string = keyVault.outputs.uri
