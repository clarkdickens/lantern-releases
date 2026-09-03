metadata name = 'Lantern deployment resource graph'
metadata description = '''
The Lantern-dedicated resource group, as decisions Q1-Q6 accept it: one Container Apps environment,
two Container Apps built from ONE digest-pinned image with different explicit role selections, Azure
SQL as the durable authority, a Storage account carrying transient queue signals and referenced blob
artifacts, a Key Vault, a Log Analytics workspace, and two separate managed identities.

NOTHING HERE HAS BEEN DEPLOYED. This template has never been submitted to Azure Resource Manager,
never run through what-if, and never validated against a subscription. What is proven is that it
compiles deterministically and that its compiled resource graph says what this repository claims it
says (tests/Lantern.Deployment.Tests). Azure role sufficiency is NOT proven: DISC-035 is open.

Every service tier, scale setting, retention window and network posture is a REQUIRED parameter with
no default. That is deliberate. A default here would be a published cost, capacity or security claim
made by omission, and 01 section 2 records that every one of those values is still provisional.
'''
metadata lanternTemplateVersion = '1'

targetScope = 'resourceGroup'

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// The immutable deployment binding (decision P3, 04 section 6, ENV-3 section 6)
// ─────────────────────────────────────────────────────────────────────────────────────────────────
// These four values are what this deployment IS. They are threaded into every resource's tags, into
// the runtime configuration of both roles, and into the name of every resource, so a plan reviewed
// for one deployment cannot be applied as another without changing what it provisions.
//
// There is no ambient alternative to any of them. The template never reads subscription().tenantId,
// tenant().tenantId or resourceGroup().location to decide what it is deploying: an authenticated
// account is evidence to check, never authority (ENV-3 section 6 phase 3).

@description('The deployment\'s own stable identity. Becomes DeploymentBinding.DeploymentId.')
@minLength(36)
@maxLength(36)
param deploymentId string

@description('''
The protected Microsoft 365 tenant GUID. Under the only supported topology this is ALSO the Azure
directory tenant (decision P2), so there is exactly one parameter for both: CDX's cross-tenant
arrangement is not expressible in this template, which is what stops a development exception from
authorizing a production plan.
''')
@minLength(36)
@maxLength(36)
param protectedTenantId string

@description('''
The subscription this plan was reviewed for. The template does not select it — ARM has already
chosen a target by the time this runs — it DECLARES it, and emits both the declared and the observed
subscription so the deployment engine can refuse a mismatch before it mutates anything (task 2.6).
''')
@minLength(36)
@maxLength(36)
param expectedSubscriptionId string

@description('The resource group this plan was reviewed for, declared for the same reason.')
@minLength(1)
param expectedResourceGroupName string

@description('The Azure region. Required: there is no "wherever the resource group is" default.')
@minLength(1)
param location string

@description('Short name fragment every resource name starts with. Lower-case letters and digits.')
@minLength(3)
@maxLength(8)
param namePrefix string

@description('The Lantern release version this deployment carries, in YY.MM.DD.build form.')
@minLength(1)
param releaseVersion string

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// The environment profile the two roles run under (M2 task 2.2, ENV-3 section 4)
// ─────────────────────────────────────────────────────────────────────────────────────────────────

@description('The explicit profile selector. Both roles refuse to start without it.')
@minLength(1)
param environmentProfileId string

@description('''
Schema version 1 of the profile contract defines CDX and Reference, and reserves Customer. Only
Reference is deployable: CDX is a development-only cross-tenant exception, and Customer needs a
profile schema version this build does not have.
''')
@allowed([
  'Reference'
])
param environmentKind string

@description('The .NET host environment both roles run under. Development is not deployable.')
@allowed([
  'Production'
  'Staging'
])
param hostEnvironment string

@description('''
The execution modes the deployed profile permits. Required and unset by default: an empty or wrong
mode set is a refusal, and picking one here would be this template deciding what a deployment is
allowed to do (ENV-3 section 4).
''')
param permittedExecutionModes array

@description('Whether any mutating mode may run. SeparatelyApproved is still not standing permission.')
@allowed([
  'Disabled'
  'SeparatelyApproved'
])
param mutationPolicy string

@description('The OIDC callback path, relative to the deployment\'s own origin.')
@minLength(1)
param signInCallbackPath string

@description('The discovery / sign-in application (client) id registered in the protected tenant.')
@minLength(36)
@maxLength(36)
param discoveryApplicationClientId string

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// The application image (M2 task 2.3)
// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Split into repository and digest on purpose. A single "image" parameter could carry a tag, and a
// tag is a mutable pointer two readers can disagree about; the release manifest pins a digest
// (release-manifest-schema.md section 3) and so does this. The digest's length is fixed at exactly
// 'sha256:' plus 64 hex characters, so a tag cannot be smuggled through it.

@description('Registry and repository, with no tag and no digest. Example: ghcr.io/example/lantern')
@minLength(1)
param containerImageRepository string

@description('The image digest, exactly "sha256:" followed by 64 hexadecimal characters.')
@minLength(71)
@maxLength(71)
param containerImageDigest string

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Sizing, scale and posture — every one of these is required and unselected
// ─────────────────────────────────────────────────────────────────────────────────────────────────

@description('Web container CPU cores, as a decimal string (ARM types it as a float). Example: "0.5"')
@minLength(1)
param webContainerCpu string

@description('Web container memory. Example: "1Gi"')
@minLength(1)
param webContainerMemory string

@description('Web replica floor. Not selected here: the console must stay reachable, and how many replicas that takes is unmeasured.')
@minValue(0)
param webMinReplicas int

@description('Web replica ceiling.')
@minValue(1)
param webMaxReplicas int

@description('Concurrent requests per web replica before the platform adds one. Unmeasured, therefore unselected.')
@minValue(1)
param webScaleRuleConcurrentRequests int

@description('Scanner container CPU cores, as a decimal string.')
@minLength(1)
param scannerContainerCpu string

@description('Scanner container memory.')
@minLength(1)
param scannerContainerMemory string

@description('Scanner replica floor. Zero is the designed idle state (01 section 4), but it is still supplied, not assumed.')
@minValue(0)
param scannerMinReplicas int

@description('Scanner replica ceiling. 01 section 2 publishes a per-band target; every value in that table is provisional and is not a deployment input.')
@minValue(1)
param scannerMaxReplicas int

@description('Queue length per scanner replica for the KEDA scale rule.')
@minValue(1)
param scannerQueueScaleRuleQueueLength int

@description('Seconds a replica is given to drain on SIGTERM before the platform kills it. Both roles handle SIGTERM and exit 0 (task 2.3).')
@minValue(1)
param terminationGracePeriodSeconds int

@description('Azure SQL database SKU. An object with name, tier and capacity - unselected here, because service tier and sizing stay provisional until bounded M2 evidence (decision D6, 01 section 2).')
param sqlDatabaseSku object

@description('Maximum database size in bytes.')
@minValue(1)
param sqlDatabaseMaxSizeBytes int

// ── The SQL cost and residency posture, stated rather than defaulted (M2 task 2.21) ───────────────
//
// These three used to be absent, and absence is not neutral: Resource Manager would have applied the
// SERVICE defaults - a 60-minute auto-pause delay, 0.5 minimum vCores and GEO-REDUNDANT backup
// storage that replicates this database's backups to Microsoft's paired region. None of those three
// appeared in a reviewed plan, none was covered by its digest, and the third is a data-residency fact
// in a product sold on the customer holding their own data in their own subscription (DISC-099,
// DISC-100).
//
// Required, with no default, for exactly the reason every other value here is: a default would be a
// cost posture and a residency posture chosen by omission. This template still selects nothing - it
// makes the choice statable and refusable, and the values come from a reviewed parameter file.
//
// The compatibility this template CANNOT check is checked before anything is submitted: auto-pause is
// a General Purpose serverless capability, and a provisioned SKU paired with these values would make
// the reviewed plan assert a pause the compute model cannot honour. Lantern.Deployment's
// DeploymentPosture refuses that combination in preflight, before a credential is resolved and before
// the provider is contacted.

@description('''
Minutes of inactivity after which the serverless database auto-pauses, or -1 to disable auto-pausing.
Microsoft documents a minimum of 15 and a maximum of 10,080 (seven days); the 60-minute service
default is deliberately NOT taken, because 01 section 2's between-sweeps cost claim rests on this
value and a plan that does not state it is claiming a posture nobody chose.
''')
@minValue(-1)
@maxValue(10080)
param sqlAutoPauseDelayMinutes int

@description('''
Minimum vCores the serverless database always has allocated while it is online, as a decimal string
(ARM types it as a number, and Bicep has no float literal - the same reason webContainerCpu is a
string). It sets the floor of the compute bill, so it is supplied, never assumed.
''')
@minLength(1)
param sqlMinCapacityVCores string

@description('''
Where automated database backups are stored. Geo and GeoZone replicate this database's backups to the
paired region and therefore OUT of the region the operator chose; Local and Zone do not. Required and
unselected: this is a residency decision as much as a cost one, and the accepted Standard_ZRS choice
covers Lantern's blob artifacts only - it says nothing about SQL backups.
''')
@allowed([
  'Geo'
  'GeoZone'
  'Local'
  'Zone'
])
param sqlBackupStorageRedundancy string

@description('Display name of the Entra principal that owns the SQL server. Never a SQL login: this template creates no password anywhere.')
@minLength(1)
param sqlEntraAdminLogin string

@description('Object id of that Entra principal.')
@minLength(36)
@maxLength(36)
param sqlEntraAdminObjectId string

@description('Whether that principal is a user, a group or an application.')
@allowed([
  'User'
  'Group'
  'Application'
])
param sqlEntraAdminPrincipalType string

@description('''
Whether the SQL server answers on its public endpoint. Required and unselected: private endpoints
and VNet integration are deferred by Q4 until customer evidence justifies their operational cost,
and which of the remaining postures a deployment takes is not a decision this template may make.
''')
@allowed([
  'Enabled'
  'Disabled'
])
param sqlPublicNetworkAccess string

@description('Whether to create the "allow Azure services" firewall rule. Only meaningful when the public endpoint is enabled.')
param sqlAllowAzureServiceAccess bool

@description('Storage account SKU.')
@allowed([
  'Standard_LRS'
  'Standard_ZRS'
  'Standard_GRS'
  'Standard_GZRS'
])
param storageAccountSku string

@description('Key Vault SKU.')
@allowed([
  'standard'
  'premium'
])
param keyVaultSku string

@description('Soft-delete retention in days.')
@minValue(7)
@maxValue(90)
param keyVaultSoftDeleteRetentionDays int

@description('Whether purge protection is on. Irreversible once enabled, which is exactly why it is not defaulted.')
param keyVaultEnablePurgeProtection bool

@description('Whether the vault answers on its public endpoint.')
@allowed([
  'Enabled'
  'Disabled'
])
param keyVaultPublicNetworkAccess string

@description('Log Analytics SKU.')
@allowed([
  'PerGB2018'
  'CapacityReservation'
])
param logAnalyticsSku string

@description('Log retention in days. 01 section 1.3 intends 90 to match the scan-log policy; the installer supplies it, this template does not assume it.')
@minValue(30)
@maxValue(730)
param logAnalyticsRetentionDays int

@description('''
The workspace's daily ingestion ceiling in GB, as a decimal string, or "-1" for no ceiling. Required
and unselected (M2 task 2.21, DISC-101): the environment's diagnostic setting forwards allLogs, so
without a stated ceiling nothing in this deployment bounds what a log loop can be billed for - and a
ceiling is not a free win either, because Microsoft documents that when it is reached DATA COLLECTION
STOPS. Both answers are postures somebody has to choose; neither is taken by omission.

This template establishes no alerting and no behaviour at the cap. Whether reaching it should notify
anyone is an operational decision this package does not make.
''')
@minLength(1)
param logAnalyticsDailyQuotaGb string

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Secret references — URIs only. No secret value appears in this template or its parameters.
// ─────────────────────────────────────────────────────────────────────────────────────────────────

@description('Key Vault URI of the discovery application credential the SCANNER reads. A URI, never a value.')
@minLength(1)
param discoveryCredentialVaultUri string

@description('Key Vault URI of the sign-in application credential the WEB role reads. A URI, never a value.')
@minLength(1)
param signInCredentialVaultUri string

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Role assignments (decision Q3 / D3, DISC-035 OPEN)
// ─────────────────────────────────────────────────────────────────────────────────────────────────
// No built-in role GUID is baked into this template. Each runtime assignment takes its role
// definition as an explicit input, because selecting one would be claiming a role matrix nobody has
// proved - which is precisely what DISC-035 is still open about.
//
// roleAssignmentMode is how Q3's two administrator shapes are both expressible without either being
// the default: 'InTemplate' is the combined administrator who also holds role-assignment authority;
// 'DeclareOnly' provisions everything else and emits the exact plan for a separate access
// administrator to execute and for the engine to verify independently.

@description('Whether this deployment creates the runtime role assignments or only declares them.')
@allowed([
  'InTemplate'
  'DeclareOnly'
])
param roleAssignmentMode string

// NO ROLE-DEFINITION PARAMETERS. Removed in M2 task 2.11, deliberately and not as tidying.
//
// Five parameters used to arrive here, each accepting any 36-character string and each becoming the
// authority one runtime identity would hold for the life of the deployment. A @minLength(36) is not
// a constraint on WHICH role a GUID names, so a reviewed parameter file could have substituted
// Storage Blob Data Owner for Storage Blob Data Contributor, or Key Vault Administrator for Key
// Vault Secrets User, without changing a single thing a reviewer would notice - the deployment plan
// digest covers the values, not their meaning.
//
// The six role definitions now live in modules/roles.bicep as variables, bound into this compiled
// template and therefore into the release manifest that binds the template by digest. Changing what
// a runtime identity may do now requires editing the source, recompiling, and re-signing.
//
// See deploy/authority/authority-matrix.json for which role each assignment uses and the published
// definition it was selected against.

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Derived names and tags — every one of them carries the binding
// ─────────────────────────────────────────────────────────────────────────────────────────────────

var bindingSuffix = uniqueString(deploymentId, protectedTenantId)

var names = {
  logAnalytics: '${namePrefix}-law-${bindingSuffix}'
  containerAppsEnvironment: '${namePrefix}-env-${bindingSuffix}'
  webApp: '${namePrefix}-web-${bindingSuffix}'
  scannerApp: '${namePrefix}-scan-${bindingSuffix}'
  webIdentity: '${namePrefix}-id-web-${bindingSuffix}'
  scannerIdentity: '${namePrefix}-id-scan-${bindingSuffix}'
  storageAccount: '${toLower(namePrefix)}st${bindingSuffix}'
  keyVault: '${namePrefix}kv${bindingSuffix}'
  sqlServer: '${toLower(namePrefix)}-sql-${bindingSuffix}'
  sqlDatabase: 'lantern'
}

var bindingTags = {
  'lantern-deployment-id': deploymentId
  'lantern-protected-tenant-id': protectedTenantId
  'lantern-environment-profile': environmentProfileId
  'lantern-environment-kind': environmentKind
  'lantern-version': releaseVersion
}

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Modules
// ─────────────────────────────────────────────────────────────────────────────────────────────────

module identities 'modules/identity.bicep' = {
  name: 'lantern-identities'
  params: {
    location: location
    tags: bindingTags
    webIdentityName: names.webIdentity
    scannerIdentityName: names.scannerIdentity
  }
}

module observability 'modules/observability.bicep' = {
  name: 'lantern-observability'
  params: {
    location: location
    tags: bindingTags
    workspaceName: names.logAnalytics
    sku: logAnalyticsSku
    retentionInDays: logAnalyticsRetentionDays
    dailyQuotaGb: logAnalyticsDailyQuotaGb
  }
}

module data 'modules/data.bicep' = {
  name: 'lantern-data'
  params: {
    location: location
    tags: bindingTags
    storageAccountName: names.storageAccount
    storageAccountSku: storageAccountSku
    keyVaultName: names.keyVault
    keyVaultSku: keyVaultSku
    keyVaultTenantId: protectedTenantId
    keyVaultSoftDeleteRetentionDays: keyVaultSoftDeleteRetentionDays
    keyVaultEnablePurgeProtection: keyVaultEnablePurgeProtection
    keyVaultPublicNetworkAccess: keyVaultPublicNetworkAccess
    sqlServerName: names.sqlServer
    sqlDatabaseName: names.sqlDatabase
    sqlDatabaseSku: sqlDatabaseSku
    sqlDatabaseMaxSizeBytes: sqlDatabaseMaxSizeBytes
    sqlAutoPauseDelayMinutes: sqlAutoPauseDelayMinutes
    sqlMinCapacityVCores: sqlMinCapacityVCores
    sqlBackupStorageRedundancy: sqlBackupStorageRedundancy
    sqlEntraAdminLogin: sqlEntraAdminLogin
    sqlEntraAdminObjectId: sqlEntraAdminObjectId
    sqlEntraAdminPrincipalType: sqlEntraAdminPrincipalType
    sqlAdminTenantId: protectedTenantId
    sqlPublicNetworkAccess: sqlPublicNetworkAccess
    sqlAllowAzureServiceAccess: sqlAllowAzureServiceAccess
  }
}

module runtime 'modules/containerapps.bicep' = {
  name: 'lantern-runtime'
  params: {
    location: location
    tags: bindingTags
    environmentName: names.containerAppsEnvironment
    webAppName: names.webApp
    scannerAppName: names.scannerApp
    logAnalyticsWorkspaceResourceId: observability.outputs.workspaceResourceId
    containerImageRepository: containerImageRepository
    containerImageDigest: containerImageDigest
    webIdentityResourceId: identities.outputs.webIdentityResourceId
    webIdentityClientId: identities.outputs.webIdentityClientId
    scannerIdentityResourceId: identities.outputs.scannerIdentityResourceId
    scannerIdentityClientId: identities.outputs.scannerIdentityClientId
    signInCredentialVaultUri: signInCredentialVaultUri
    discoveryCredentialVaultUri: discoveryCredentialVaultUri
    deploymentId: deploymentId
    protectedTenantId: protectedTenantId
    expectedSubscriptionId: expectedSubscriptionId
    expectedResourceGroupName: expectedResourceGroupName
    environmentProfileId: environmentProfileId
    environmentKind: environmentKind
    hostEnvironment: hostEnvironment
    permittedExecutionModes: permittedExecutionModes
    mutationPolicy: mutationPolicy
    signInCallbackPath: signInCallbackPath
    discoveryApplicationClientId: discoveryApplicationClientId
    sqlServerFullyQualifiedDomainName: data.outputs.sqlServerFullyQualifiedDomainName
    sqlDatabaseName: data.outputs.sqlDatabaseName
    queueServiceUri: data.outputs.queueServiceUri
    storageAccountName: data.outputs.storageAccountName
    scanWakeQueueName: data.outputs.scanWakeQueueName
    webContainerCpu: webContainerCpu
    webContainerMemory: webContainerMemory
    webMinReplicas: webMinReplicas
    webMaxReplicas: webMaxReplicas
    webScaleRuleConcurrentRequests: webScaleRuleConcurrentRequests
    scannerContainerCpu: scannerContainerCpu
    scannerContainerMemory: scannerContainerMemory
    scannerMinReplicas: scannerMinReplicas
    scannerMaxReplicas: scannerMaxReplicas
    scannerQueueScaleRuleQueueLength: scannerQueueScaleRuleQueueLength
    terminationGracePeriodSeconds: terminationGracePeriodSeconds
  }
}

module roles 'modules/roles.bicep' = {
  name: 'lantern-roles'
  params: {
    roleAssignmentMode: roleAssignmentMode
    webPrincipalId: identities.outputs.webIdentityPrincipalId
    scannerPrincipalId: identities.outputs.scannerIdentityPrincipalId
    webIdentityName: names.webIdentity
    scannerIdentityName: names.scannerIdentity
    keyVaultName: names.keyVault
    storageAccountName: names.storageAccount
  }
  dependsOn: [
    data
  ]
}

// ─────────────────────────────────────────────────────────────────────────────────────────────────
// Outputs — identifiers only
// ─────────────────────────────────────────────────────────────────────────────────────────────────
// A deployment output is copied into evidence bundles, terminal transcripts and support tickets, so
// the rule here is absolute and mechanically enforced: no secret, credential, connection string,
// key, token or shared access signature, and no list*() function anywhere in this template that
// could produce one. Everything below is an identifier, a name, a URL or a declared intention.

@description('The deployment binding this plan was reviewed for, echoed back so an engine can compare it with what it was told to deploy.')
output declaredBinding object = {
  deploymentId: deploymentId
  protectedTenantId: protectedTenantId
  azureDirectoryTenantId: protectedTenantId
  expectedSubscriptionId: expectedSubscriptionId
  expectedResourceGroupName: expectedResourceGroupName
  environmentProfileId: environmentProfileId
  environmentKind: environmentKind
  topologyKind: 'SameTenant'
  releaseVersion: releaseVersion
}

@description('''
What ARM says this deployment actually landed on. Emitted beside the declared binding rather than
compared here, because a Bicep template has no assertion primitive: the comparison and the refusal
belong to the deployment engine (task 2.6), and stating both facts is what makes that refusal
possible. This template never uses either value to DECIDE anything.
''')
output observedTarget object = {
  subscriptionId: subscription().subscriptionId
  resourceGroupName: resourceGroup().name
  // The linter's no-loc-expr-outside-params rule exists to stop a template DERIVING a resource's
  // location from ambient context, which is the same failure this template is guarding against and
  // is why `location` above is a required parameter with no default. This is the opposite use: an
  // OBSERVATION emitted for comparison, feeding nothing.
  #disable-next-line no-loc-expr-outside-params
  location: resourceGroup().location
}

@description('The single digest-pinned image both roles run.')
output containerImage string = runtime.outputs.containerImage

@description('The web role\'s public HTTPS origin.')
output deploymentOrigin string = runtime.outputs.deploymentOrigin

@description('Resource ids of everything this template provisions.')
output resourceIds object = {
  logAnalyticsWorkspace: observability.outputs.workspaceResourceId
  containerAppsEnvironment: runtime.outputs.environmentResourceId
  webApp: runtime.outputs.webAppResourceId
  scannerApp: runtime.outputs.scannerAppResourceId
  webIdentity: identities.outputs.webIdentityResourceId
  scannerIdentity: identities.outputs.scannerIdentityResourceId
  storageAccount: data.outputs.storageAccountResourceId
  keyVault: data.outputs.keyVaultResourceId
  sqlServer: data.outputs.sqlServerResourceId
  sqlDatabase: data.outputs.sqlDatabaseResourceId
}

@description('The two runtime principals, named so an administrator can see exactly who is being granted anything.')
output runtimePrincipals object = {
  web: {
    resourceId: identities.outputs.webIdentityResourceId
    principalId: identities.outputs.webIdentityPrincipalId
    clientId: identities.outputs.webIdentityClientId
  }
  scanner: {
    resourceId: identities.outputs.scannerIdentityResourceId
    principalId: identities.outputs.scannerIdentityPrincipalId
    clientId: identities.outputs.scannerIdentityClientId
  }
}

@description('Whether the runtime role assignments were created here or declared for a separate access administrator.')
output roleAssignmentMode string = roles.outputs.roleAssignmentMode

@description('The exact runtime role-assignment plan, for review before apply and independent verification after.')
output runtimeRoleAssignmentPlan array = roles.outputs.runtimeRoleAssignmentPlan

@description('Authorities and grants this template deliberately does not represent.')
output notAssignedHere array = roles.outputs.notAssignedHere

@description('The durable-state topology, stated so the plan itself records which store is authoritative.')
output stateTopology object = {
  durableAuthority: 'Azure SQL — every durable product record, binding-scoped and fail-closed.'
  transientSignal: 'One Storage queue, ${data.outputs.scanWakeQueueName}. Safe to lose and safe to duplicate; it grants no authority and never decides that a scan runs.'
  referencedArtifacts: 'Blob containers holding artifacts that tenant-bound SQL rows reference. Never an alternate source of truth and never enumerated to discover work.'
  blobContainers: data.outputs.blobContainerNames
}
