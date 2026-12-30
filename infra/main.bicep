targetScope = 'resourceGroup'

// Parameters
@description('Primary Azure region for resources.')
param location string = 'eastus2'

@description('Secondary Azure region for HA resources.')
param secondaryLocation string = 'westus3'

@description('Environment name (from azd).')
param environment string

@description('Project name used for resource naming.')
param projectName string = 'ha-containerapp'

@description('Principal ID of the deploying user (azd auto-provides via AZURE_PRINCIPAL_ID).')
param principalId string

@minLength(1)
@description('VM admin username for PostgreSQL VMs.')
@secure()
param vmAdminUsername string

@minLength(12)
@description('VM admin password for PostgreSQL VMs.')
@secure()
param vmAdminPassword string

@minLength(12)
@description('PostgreSQL superuser password.')
@secure()
param postgresAdminPassword string

@minLength(12)
@description('PostgreSQL replication password.')
@secure()
param postgresReplicationPassword string

@minLength(12)
@description('PostgreSQL application user password.')
@secure()
param postgresAppPassword string

@description('EDB PostgreSQL Windows x64 installer URL.')
param postgresInstallerUrl string
@description('SHA-256 published by EDB for the selected installer.')
@minLength(64)
@maxLength(64)
param postgresInstallerSha256 string

@description('Set by the failover script. Keeps the old primary fenced and skips database bootstrap.')
param postgresFailedOver bool = false

// Variables
var uniqueSuffix = uniqueString(resourceGroup().id)
var tags = {
  Environment: environment
  ManagedBy: 'Bicep'
  Project: 'ha-container-apps-multiregion'
  SecurityControl: 'Ignore'
}

// Tag the resource group
@description('Apply standard tags to the resource group itself.')
resource rgTags 'Microsoft.Resources/tags@2024-03-01' = {
  name: 'default'
  properties: {
    tags: tags
  }
}

// Module: Monitoring (Log Analytics + App Insights per region)
module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring-deploy'
  params: {
    location: location
    secondaryLocation: secondaryLocation
    environment: environment
    projectName: projectName
    tags: tags
  }
}

// Module: Networking (VNets + NSGs per region)
module networking 'modules/networking.bicep' = {
  name: 'networking-deploy'
  params: {
    location: location
    secondaryLocation: secondaryLocation
    environment: environment
    projectName: projectName
    tags: tags
    fencePrimaryDatabase: postgresFailedOver
  }
}

// Module: Key Vault
module keyVault 'modules/key-vault.bicep' = {
  name: 'key-vault-deploy'
  params: {
    location: location
    environment: environment
    tags: tags
    uniqueSuffix: uniqueSuffix
    principalId: principalId
  }
}

// Module: Container Registry (geo-replicated)
module containerRegistry 'modules/container-registry.bicep' = {
  name: 'container-registry-deploy'
  params: {
    location: location
    secondaryLocation: secondaryLocation
    environment: environment
    tags: tags
    uniqueSuffix: uniqueSuffix
  }
}

// Module: Virtual Machines (PostgreSQL primary + replica)
module virtualMachines 'modules/virtual-machine.bicep' = {
  name: 'virtual-machines-deploy'
  params: {
    location: location
    secondaryLocation: secondaryLocation
    tags: tags
    uniqueSuffix: uniqueSuffix
    adminUsername: vmAdminUsername
    adminPassword: vmAdminPassword
    primarySubnetId: networking.outputs.primaryDbSubnetId
    secondarySubnetId: networking.outputs.secondaryDbSubnetId
  }
}

// Module: PostgreSQL install and streaming replication
module postgresql 'modules/postgresql.bicep' = if (!postgresFailedOver) {
  name: 'postgresql-deploy'
  params: {
    location: location
    secondaryLocation: secondaryLocation
    primaryVmName: virtualMachines.outputs.primaryVmName
    secondaryVmName: virtualMachines.outputs.secondaryVmName
    installerUrl: postgresInstallerUrl
    installerSha256: postgresInstallerSha256
    adminPassword: postgresAdminPassword
    replicationPassword: postgresReplicationPassword
    appPassword: postgresAppPassword
  }
}

// Module: Container Apps (environments + apps per region)
module containerApps 'modules/container-apps.bicep' = {
  name: 'container-apps-deploy'
  dependsOn: [postgresql]
  params: {
    // Npgsql picks whichever host is the writable primary, so promotion needs no app change.
    postgresConnectionString: 'Host=10.0.2.4,10.1.2.4;Port=5432;Database=manufacturing;Username=app_user;Password=${postgresAppPassword};SSL Mode=Require;Target Session Attributes=read-write;Timeout=5'
    location: location
    secondaryLocation: secondaryLocation
    environment: environment
    projectName: projectName
    tags: tags
    primaryAppsSubnetId: networking.outputs.primaryAppsSubnetId
    secondaryAppsSubnetId: networking.outputs.secondaryAppsSubnetId
    primaryLogAnalyticsId: monitoring.outputs.primaryLogAnalyticsId
    secondaryLogAnalyticsId: monitoring.outputs.secondaryLogAnalyticsId
    primaryAppInsightsConnectionString: monitoring.outputs.primaryAppInsightsConnectionString
    secondaryAppInsightsConnectionString: monitoring.outputs.secondaryAppInsightsConnectionString
    containerRegistryName: containerRegistry.outputs.registryName
    keyVaultName: keyVault.outputs.keyVaultName
  }
}

// Module: Azure Front Door
module frontDoor 'modules/front-door.bicep' = {
  name: 'front-door-deploy'
  params: {
    environment: environment
    projectName: projectName
    tags: tags
    primaryContainerAppFqdn: containerApps.outputs.primaryContainerAppFqdn
    secondaryContainerAppFqdn: containerApps.outputs.secondaryContainerAppFqdn
  }
}

// Outputs
output AZURE_CONTAINER_REGISTRY_ENDPOINT string = containerRegistry.outputs.loginServer
output frontDoorEndpoint string = frontDoor.outputs.frontDoorEndpoint
output primaryContainerAppFqdn string = containerApps.outputs.primaryContainerAppFqdn
output secondaryContainerAppFqdn string = containerApps.outputs.secondaryContainerAppFqdn
output containerRegistryLoginServer string = containerRegistry.outputs.loginServer
output keyVaultName string = keyVault.outputs.keyVaultName
output primaryDbVmName string = virtualMachines.outputs.primaryVmName
output secondaryDbVmName string = virtualMachines.outputs.secondaryVmName
output primaryDbNsgName string = networking.outputs.primaryDbNsgName
output primaryLogAnalyticsName string = monitoring.outputs.primaryLogAnalyticsName
