using './main.bicep'

param environment = readEnvironmentVariable('AZURE_ENV_NAME', 'dev')
param location = readEnvironmentVariable('AZURE_LOCATION', 'eastus2')
param secondaryLocation = 'westus3'
param principalId = readEnvironmentVariable('AZURE_PRINCIPAL_ID', '')
param vmAdminUsername = readEnvironmentVariable('VM_ADMIN_USERNAME', 'azureadmin')
param vmAdminPassword = readEnvironmentVariable('VM_ADMIN_PASSWORD', '')
