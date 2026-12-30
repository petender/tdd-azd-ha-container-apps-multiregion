using './main.bicep'

param environment = readEnvironmentVariable('AZURE_ENV_NAME', 'dev')
param location = readEnvironmentVariable('AZURE_LOCATION', 'eastus2')
param secondaryLocation = readEnvironmentVariable('AZURE_SECONDARY_LOCATION', 'westus3')
param principalId = readEnvironmentVariable('AZURE_PRINCIPAL_ID', '')
param vmAdminUsername = readEnvironmentVariable('VM_ADMIN_USERNAME', 'azureadmin')
param vmAdminPassword = readEnvironmentVariable('VM_ADMIN_PASSWORD')
param postgresAdminPassword = readEnvironmentVariable('POSTGRES_ADMIN_PASSWORD')
param postgresReplicationPassword = readEnvironmentVariable('POSTGRES_REPLICATION_PASSWORD')
param postgresAppPassword = readEnvironmentVariable('POSTGRES_APP_PASSWORD')
param postgresInstallerUrl = readEnvironmentVariable('POSTGRES_INSTALLER_URL')
param postgresInstallerSha256 = readEnvironmentVariable('POSTGRES_INSTALLER_SHA256')
param postgresFailedOver = readEnvironmentVariable('POSTGRES_FAILED_OVER', 'false') == 'true'
