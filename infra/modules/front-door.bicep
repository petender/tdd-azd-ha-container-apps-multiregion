@description('Environment name.')
param environment string

@description('Project name.')
param projectName string

@description('Resource tags.')
param tags object

@description('Primary Container App FQDN.')
param primaryContainerAppFqdn string

@description('Secondary Container App FQDN.')
param secondaryContainerAppFqdn string

// Front Door profile name
var afdName = 'afd-${projectName}-${environment}'

module frontDoor 'br/public:avm/res/cdn/profile:0.7.0' = {
  name: '${afdName}-deploy'
  params: {
    name: afdName
    location: 'global'
    tags: tags
    sku: 'Standard_AzureFrontDoor'
    originResponseTimeoutSeconds: 60
    afdEndpoints: [
      {
        name: 'ep-haca-${take(replace(environment, '-', ''), 10)}'
        enabledState: 'Enabled'
        routes: [
          {
            name: 'route-default'
            originGroupName: 'og-containerapp'
            patternsToMatch: [
              '/*'
            ]
            forwardingProtocol: 'HttpsOnly'
            httpsRedirect: 'Enabled'
            linkToDefaultDomain: 'Enabled'
          }
        ]
      }
    ]
    originGroups: [
      {
        name: 'og-containerapp'
        loadBalancingSettings: {
          sampleSize: 4
          successfulSamplesRequired: 3
          additionalLatencyInMilliseconds: 50
        }
        healthProbeSettings: {
          probePath: '/healthz'
          probeRequestType: 'GET'
          probeProtocol: 'Https'
          probeIntervalInSeconds: 30
        }
        origins: [
          {
            name: 'origin-primary'
            hostName: primaryContainerAppFqdn
            httpPort: 80
            httpsPort: 443
            originHostHeader: primaryContainerAppFqdn
            priority: 1
            weight: 1000
            enabledState: 'Enabled'
          }
          {
            name: 'origin-secondary'
            hostName: secondaryContainerAppFqdn
            httpPort: 80
            httpsPort: 443
            originHostHeader: secondaryContainerAppFqdn
            priority: 2
            weight: 1000
            enabledState: 'Enabled'
          }
        ]
      }
    ]
  }
}

// Outputs
output frontDoorId string = frontDoor.outputs.resourceId
output frontDoorEndpoint string = frontDoor.outputs.uri
