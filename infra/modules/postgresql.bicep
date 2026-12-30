@description('Primary Azure region.')
param location string

@description('Secondary Azure region.')
param secondaryLocation string

param primaryVmName string
param secondaryVmName string

@description('EDB PostgreSQL Windows x64 installer URL.')
param installerUrl string
param installerSha256 string

@secure()
param adminPassword string

@secure()
param replicationPassword string

@secure()
param appPassword string

var script = loadTextContent('../../scripts/Install-PostgreSql.ps1')
var secrets = [
  { name: 'AdminPassword', value: adminPassword }
  { name: 'ReplicationPassword', value: replicationPassword }
  { name: 'AppPassword', value: appPassword }
]

resource primaryVm 'Microsoft.Compute/virtualMachines@2024-07-01' existing = {
  name: primaryVmName
}

resource secondaryVm 'Microsoft.Compute/virtualMachines@2024-07-01' existing = {
  name: secondaryVmName
}

resource installPrimary 'Microsoft.Compute/virtualMachines/runCommands@2024-07-01' = {
  parent: primaryVm
  name: 'install-postgresql'
  location: location
  properties: {
    source: { script: script }
    parameters: [
      { name: 'Role', value: 'Primary' }
      { name: 'InstallerUrl', value: installerUrl }
      { name: 'InstallerSha256', value: installerSha256 }
    ]
    protectedParameters: secrets
    timeoutInSeconds: 3600
    asyncExecution: false
    treatFailureAsDeploymentFailure: true
  }
}

resource installStandby 'Microsoft.Compute/virtualMachines/runCommands@2024-07-01' = {
  parent: secondaryVm
  name: 'install-postgresql'
  location: secondaryLocation
  dependsOn: [installPrimary]
  properties: {
    source: { script: script }
    parameters: [
      { name: 'Role', value: 'Standby' }
      { name: 'InstallerUrl', value: installerUrl }
      { name: 'InstallerSha256', value: installerSha256 }
    ]
    protectedParameters: secrets
    timeoutInSeconds: 3600
    asyncExecution: false
    treatFailureAsDeploymentFailure: true
  }
}
