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

// Log Analytics Workspace (centralized)
module logAnalyticsPrimary 'br/public:avm/res/operational-insights/workspace:0.9.0' = {
  name: 'log-analytics-primary-deploy'
  params: {
    name: 'log-${projectName}-${environment}'
    location: location
    tags: tags
    skuName: 'PerGB2018'
    dataRetention: 30
  }
}

module logAnalyticsSecondary 'br/public:avm/res/operational-insights/workspace:0.9.0' = {
  name: 'log-analytics-secondary-deploy'
  params: {
    name: 'log-${projectName}-sec-${environment}'
    location: secondaryLocation
    tags: tags
    skuName: 'PerGB2018'
    dataRetention: 30
  }
}

// Application Insights (Primary)
module appInsightsPrimary 'br/public:avm/res/insights/component:0.4.0' = {
  name: 'app-insights-primary-deploy'
  params: {
    name: 'appi-${projectName}-${environment}'
    location: location
    tags: tags
    workspaceResourceId: logAnalyticsPrimary.outputs.resourceId
    kind: 'web'
    applicationType: 'web'
  }
}

// Application Insights (Secondary)
module appInsightsSecondary 'br/public:avm/res/insights/component:0.4.0' = {
  name: 'app-insights-secondary-deploy'
  params: {
    name: 'appi-${projectName}-sec-${environment}'
    location: secondaryLocation
    tags: tags
    workspaceResourceId: logAnalyticsSecondary.outputs.resourceId
    kind: 'web'
    applicationType: 'web'
  }
}

// Outputs
output primaryLogAnalyticsId string = logAnalyticsPrimary.outputs.resourceId
output primaryLogAnalyticsName string = logAnalyticsPrimary.outputs.name
output secondaryLogAnalyticsId string = logAnalyticsSecondary.outputs.resourceId
output secondaryLogAnalyticsName string = logAnalyticsSecondary.outputs.name
output primaryAppInsightsId string = appInsightsPrimary.outputs.resourceId
output primaryAppInsightsConnectionString string = appInsightsPrimary.outputs.connectionString
output secondaryAppInsightsId string = appInsightsSecondary.outputs.resourceId
output secondaryAppInsightsConnectionString string = appInsightsSecondary.outputs.connectionString
