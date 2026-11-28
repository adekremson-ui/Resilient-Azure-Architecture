@description('Primary Azure region')
param primaryLocation string = 'eastus'

@description('Secondary Azure region')
param secondaryLocation string = 'westus'

@description('Unique application name prefix')
param appNamePrefix string = 'edtech-resilient'

@secure()
@description('SQL administrator password')
param sqlAdministratorPassword string

var primaryAppName = '${appNamePrefix}-primary'
var secondaryAppName = '${appNamePrefix}-secondary'
var primarySqlServerName = '${appNamePrefix}-sql-primary'
var secondarySqlServerName = '${appNamePrefix}-sql-secondary'
var primaryStorageName = toLower(replace('${appNamePrefix}primary', '-', ''))
var secondaryStorageName = toLower(replace('${appNamePrefix}secondary', '-', ''))

resource primaryPlan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: '${appNamePrefix}-plan-primary'
  location: primaryLocation
  sku: {
    name: 'P1v3'
    tier: 'PremiumV3'
    size: 'P1v3'
    capacity: 3
  }
  properties: {
    reserved: true
    zoneRedundant: true
  }
}

resource secondaryPlan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: '${appNamePrefix}-plan-secondary'
  location: secondaryLocation
  sku: {
    name: 'P1v3'
    tier: 'PremiumV3'
    size: 'P1v3'
    capacity: 3
  }
  properties: {
    reserved: true
    zoneRedundant: true
  }
}

resource primaryApp 'Microsoft.Web/sites@2023-12-01' = {
  name: primaryAppName
  location: primaryLocation
  kind: 'app,linux'
  properties: {
    serverFarmId: primaryPlan.id
    httpsOnly: true
  }
}

resource secondaryApp 'Microsoft.Web/sites@2023-12-01' = {
  name: secondaryAppName
  location: secondaryLocation
  kind: 'app,linux'
  properties: {
    serverFarmId: secondaryPlan.id
    httpsOnly: true
  }
}

resource primarySqlServer 'Microsoft.Sql/servers@2023-08-01-preview' = {
  name: primarySqlServerName
  location: primaryLocation
  properties: {
    administratorLogin: 'sqladmin'
    administratorLoginPassword: sqlAdministratorPassword
    minimalTlsVersion: '1.2'
  }
}

resource secondarySqlServer 'Microsoft.Sql/servers@2023-08-01-preview' = {
  name: secondarySqlServerName
  location: secondaryLocation
  properties: {
    administratorLogin: 'sqladmin'
    administratorLoginPassword: sqlAdministratorPassword
    minimalTlsVersion: '1.2'
  }
}

resource primarySqlDatabase 'Microsoft.Sql/servers/databases@2023-08-01-preview' = {
  parent: primarySqlServer
  name: 'EdTech'
  location: primaryLocation
  sku: {
    name: 'GP_Gen5'
    tier: 'GeneralPurpose'
    family: 'Gen5'
    capacity: 4
  }
  properties: {
    zoneRedundant: true
  }
}

resource sqlFailoverGroup 'Microsoft.Sql/servers/failoverGroups@2023-08-01-preview' = {
  parent: primarySqlServer
  name: '${appNamePrefix}-fog'
  properties: {
    partnerServers: [
      {
        id: secondarySqlServer.id
      }
    ]
    readWriteEndpoint: {
      failoverPolicy: 'Automatic'
      failoverWithDataLossGracePeriodMinutes: 60
    }
    readOnlyEndpoint: {
      failoverPolicy: 'Disabled'
    }
    databases: [
      primarySqlDatabase.id
    ]
  }
}

resource primaryStorage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: take(primaryStorageName, 24)
  location: primaryLocation
  sku: {
    name: 'Standard_GZRS'
  }
  kind: 'StorageV2'
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    supportsHttpsTrafficOnly: true
  }
}

resource secondaryStorage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: take(secondaryStorageName, 24)
  location: secondaryLocation
  sku: {
    name: 'Standard_GZRS'
  }
  kind: 'StorageV2'
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    supportsHttpsTrafficOnly: true
  }
}

resource frontDoor 'Microsoft.Cdn/profiles@2023-05-01' = {
  name: '${appNamePrefix}-afd'
  location: 'global'
  sku: {
    name: 'Premium_AzureFrontDoor'
  }
}

resource afdEndpoint 'Microsoft.Cdn/profiles/afdEndpoints@2023-05-01' = {
  parent: frontDoor
  name: '${appNamePrefix}-endpoint'
  location: 'global'
  properties: {
    enabledState: 'Enabled'
  }
}

resource originGroup 'Microsoft.Cdn/profiles/originGroups@2023-05-01' = {
  parent: frontDoor
  name: 'edtech-regional-origin-group'
  properties: {
    loadBalancingSettings: {
      sampleSize: 4
      successfulSamplesRequired: 3
      additionalLatencyInMilliseconds: 50
    }
    healthProbeSettings: {
      probePath: '/health'
      probeRequestType: 'HEAD'
      probeProtocol: 'Https'
      probeIntervalInSeconds: 30
    }
  }
}

resource primaryOrigin 'Microsoft.Cdn/profiles/originGroups/origins@2023-05-01' = {
  parent: originGroup
  name: 'east-us-origin'
  properties: {
    hostName: primaryApp.properties.defaultHostName
    httpPort: 80
    httpsPort: 443
    originHostHeader: primaryApp.properties.defaultHostName
    priority: 1
    weight: 1000
    enabledState: 'Enabled'
  }
}

resource secondaryOrigin 'Microsoft.Cdn/profiles/originGroups/origins@2023-05-01' = {
  parent: originGroup
  name: 'west-us-origin'
  properties: {
    hostName: secondaryApp.properties.defaultHostName
    httpPort: 80
    httpsPort: 443
    originHostHeader: secondaryApp.properties.defaultHostName
    priority: 2
    weight: 1000
    enabledState: 'Enabled'
  }
}

resource afdRoute 'Microsoft.Cdn/profiles/afdEndpoints/routes@2023-05-01' = {
  parent: afdEndpoint
  name: 'default-route'
  properties: {
    originGroup: {
      id: originGroup.id
    }
    supportedProtocols: [
      'Http'
      'Https'
    ]
    patternsToMatch: [
      '/*'
    ]
    forwardingProtocol: 'HttpsOnly'
    httpsRedirect: 'Enabled'
    linkToDefaultDomain: 'Enabled'
  }
  dependsOn: [
    primaryOrigin
    secondaryOrigin
  ]
}

output frontDoorEndpoint string = afdEndpoint.properties.hostName
output primaryAppHostName string = primaryApp.properties.defaultHostName
output secondaryAppHostName string = secondaryApp.properties.defaultHostName
output sqlFailoverGroupEndpoint string = '${appNamePrefix}-fog.database.windows.net'
