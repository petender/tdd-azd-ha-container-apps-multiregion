@description('Primary Azure region.')
param location string

@description('Secondary Azure region.')
param secondaryLocation string

@description('Resource tags.')
param tags object

@description('Unique suffix for naming.')
param uniqueSuffix string

@description('VM admin username.')
@secure()
param adminUsername string

@description('VM admin password.')
@secure()
param adminPassword string

@description('Primary DB subnet resource ID.')
param primarySubnetId string

@description('Secondary DB subnet resource ID.')
param secondarySubnetId string

// VM naming (Windows computer name max 15 chars)
var primaryVmName = 'pgsql-pri-${take(uniqueSuffix, 5)}'
var secondaryVmName = 'pgsql-sec-${take(uniqueSuffix, 5)}'

// Primary PostgreSQL VM
module vmPrimary 'br/public:avm/res/compute/virtual-machine:0.9.0' = {
  name: 'vm-primary-deploy'
  params: {
    name: primaryVmName
    location: location
    tags: tags
    vmSize: 'Standard_D4s_v5'
    osType: 'Windows'
    adminUsername: adminUsername
    adminPassword: adminPassword
    zone: 1
    encryptionAtHost: false
    imageReference: {
      publisher: 'MicrosoftWindowsServer'
      offer: 'WindowsServer'
      sku: '2025-datacenter-azure-edition'
      version: 'latest'
    }
    osDisk: {
      diskSizeGB: 128
      managedDisk: {
        storageAccountType: 'Premium_LRS'
      }
    }
    dataDisks: [
      {
        diskSizeGB: 1024
        lun: 0
        managedDisk: {
          storageAccountType: 'Premium_LRS'
        }
        createOption: 'Empty'
      }
    ]
    nicConfigurations: [
      {
        nicSuffix: '-nic-01'
        ipConfigurations: [
          {
            name: 'ipconfig1'
            subnetResourceId: primarySubnetId
            privateIPAllocationMethod: 'Static'
            privateIPAddress: '10.0.2.4'
          }
        ]
      }
    ]
  }
}

// Secondary PostgreSQL VM (replica)
module vmSecondary 'br/public:avm/res/compute/virtual-machine:0.9.0' = {
  name: 'vm-secondary-deploy'
  params: {
    name: secondaryVmName
    location: secondaryLocation
    tags: tags
    vmSize: 'Standard_D4s_v5'
    osType: 'Windows'
    adminUsername: adminUsername
    adminPassword: adminPassword
    zone: 1
    encryptionAtHost: false
    imageReference: {
      publisher: 'MicrosoftWindowsServer'
      offer: 'WindowsServer'
      sku: '2025-datacenter-azure-edition'
      version: 'latest'
    }
    osDisk: {
      diskSizeGB: 128
      managedDisk: {
        storageAccountType: 'Premium_LRS'
      }
    }
    dataDisks: [
      {
        diskSizeGB: 1024
        lun: 0
        managedDisk: {
          storageAccountType: 'Premium_LRS'
        }
        createOption: 'Empty'
      }
    ]
    nicConfigurations: [
      {
        nicSuffix: '-nic-01'
        ipConfigurations: [
          {
            name: 'ipconfig1'
            subnetResourceId: secondarySubnetId
            privateIPAllocationMethod: 'Static'
            privateIPAddress: '10.1.2.4'
          }
        ]
      }
    ]
  }
}

// Outputs
output primaryVmId string = vmPrimary.outputs.resourceId
output primaryVmName string = vmPrimary.outputs.name
output secondaryVmId string = vmSecondary.outputs.resourceId
output secondaryVmName string = vmSecondary.outputs.name
