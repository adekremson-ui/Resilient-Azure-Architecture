**DESIGNING A RESILIENT AZURE ARCHITECTURE**

**EdTech Platform**

5,000 students • Availability Zones • Multi-region disaster recovery

Configuration Report, Architecture Diagram, Monitoring Plan and Deployment Template

# Document Control


| Item | Value |
| --- | --- |
| Document purpose | Practical and submission-ready resilient Azure architecture |
| Platform | EdTech application serving approximately 5,000 students |
| Primary region | East US |
| Secondary region | West US |
| Service tier | Premium V3 P1v3 App Service; Azure SQL General Purpose 4 vCore; GZRS/ZRS storage |
| Global entry point | Azure Front Door Premium |
| Status | Design and deployment procedure are complete; live Azure resources and screenshots require Azure subscription access |


# Contents

# 1. Executive Summary

# 2. Requirements and Assumptions

# 3. Region and Resilience Design

# 4. Architecture Diagram

# 5. Compute Configuration

# 6. Data Layer Configuration

# 7. Azure Front Door Configuration

# 8. Monitoring and Alerting

# 9. Disaster Recovery and Failover

# 10. Security and Identity

# 11. Deployment Procedure

# 12. Validation and Acceptance Criteria

# 13. Bicep Deployment Template

# 14. Operational Runbook

# 15. Limitations and Future Improvements

# 16. Submission Evidence Checklist

 # 1. Executive Summary

This solution uses a two-region architecture for an EdTech platform serving approximately 5,000 students. East US is the primary region and West US is the warm standby. Both regions use zone-redundant services for local resiliency. Azure Front Door provides a global, health-aware entry point and removes unhealthy regional origins during failures.

The application tier uses Azure App Service Premium V3 P1v3 with three instances and zone redundancy. The relational tier uses Azure SQL Database in General Purpose 4-vCore configuration with zone redundancy and a cross-region SQL failover group. Educational documents and media use Azure Blob Storage with GZRS or ZRS, while Azure Monitor and Microsoft Defender for Cloud provide telemetry and security visibility.

This design protects against failures of an individual virtual machine, App Service worker, availability zone, Azure SQL replica or regional origin. It does not guarantee zero downtime for every failure scenario. The architecture should be validated with disaster-recovery exercises and the final configuration should confirm region and SKU availability in the tenant.

 # 2. Requirements and Assumptions


| Category | Assumption or requirement |
| --- | --- |
| Users | Approximately 5,000 students, faculty and administrators |
| Content | Relational student/course records and approximately 3 TB of hot educational content |
| Availability | Three App Service instances; zone-redundant compute and SQL; a secondary regional origin |
| Global service | Azure Front Door routes traffic by origin health and optional priority/weight |
| Residency | US-based deployment unless the organization’s compliance team specifies otherwise |
| DR objective | RTO 1 hour and RPO 15 minutes are recommended targets; actual results require testing |
| Database | Azure SQL Zone-Redundant Database; failover group to West US |
| Storage | GZRS in supported regions; ZRS is the minimum fallback if GZRS is unavailable |
| Live deployment | Not performed in this document; resource names and subscriptions are illustrative |


 # 3. Region and Resilience Design

## 3.1 Primary Region: East US

East US is proposed as the primary region because it supports Availability Zones, is geographically suitable for US users, and has a broad Azure service catalogue. East US has established operational tooling and typically provides the service SKUs required for this design. The final selection should be confirmed in the Azure subscription region availability list.

## 3.2 Secondary Region: West US

West US is selected as the secondary regional origin. It is geographically separate from East US and can host the warm standby App Service deployment and SQL failover-group secondary. Application, networking and data dependencies must be deployed with matching configuration in both regions.

## 3.3 Why a Paired-Region Pattern?

The design uses separate regional failure domains while using Azure’s global Front Door, paired-region readiness and cross-region SQL failover group. It should not rely on the same region for every tier.


| Failure | Protection | Recovery |
| --- | --- | --- |
| App instance failure | App Service with three instances | Automatic worker replacement and load distribution |
| Zone failure | Zone-redundant App Service and SQL | Traffic continues through surviving zones |
| Database failure | Zone redundancy plus geo-replicated secondary | SQL failover group listener redirects writes and reads |
| Storage failure | ZRS/GZRS replication | Storage service continues or fails over as supported |
| Region failure | West US secondary origin and SQL/Blob replicas | Front Door routes to healthy secondary; application and database are promoted |


 # 4. Architecture Diagram

![Architecture diagram](resilient-azure-architecture.png)

Figure 1: Primary and secondary regional architectures fronted by Azure Front Door.

Request flow: users connect to the Azure Front Door endpoint; Front Door performs TLS termination and health checks; requests are routed to a healthy regional origin; the application accesses SQL and Blob Storage privately or through approved network boundaries; diagnostic data is sent to Azure Monitor and Log Analytics.

 # 5. Compute Configuration

## 5.1 App Service Selection


| Setting | Recommended value | Rationale |
| --- | --- | --- |
| Plan SKU | Premium V3 P1v3 | Supports zone redundancy and minimum scale requirements |
| OS | Linux | Lower operational and licensing complexity for the supported application stack |
| Instance count | Minimum 3; maximum based on load test | Provides cross-zone distribution and capacity during instance failure |
| Zone redundancy | Enabled | Distributes capacity across Availability Zones |
| Region | East US primary; West US secondary | Multi-region failover support |
| Deployment | Deployment slots and staging validation | Reduces failed deployments and supports quick rollback |
| Autoscale | Scale on CPU, memory and HTTP queue metrics | Handles exam deadlines and seasonal demand |


## 5.2 Provisioning Steps

1.  Create separate App Service plans in East US and West US.
2.  Choose Premium V3 P1v3 or a subscription-available supported zone-redundant SKU.
3.  Set minimum instance count to 3 and enable zone redundancy.
4.  Deploy the application to the primary; import configuration and secrets through managed identity and Key Vault.
5.  Deploy an identical warm standby application in West US.
6.  Configure autoscale from a 50% CPU target or a load-test-derived threshold.
7.  Create a deployment slot, validate health, then swap to production.

## 5.3 App Service Health Configuration

-   Create a lightweight unauthenticated /health endpoint that checks process startup and critical downstream dependencies.
-   Use an endpoint that returns HTTP 200 only when the service can perform essential work.
-   Enable Always On.
-   Configure Front Door health probes to call /health at a practical interval.
-   Do not make the health endpoint perform destructive work or report healthy while SQL or storage is unavailable.

 # 6. Data Layer Configuration

## 6.1 Azure SQL Database


| Setting | Primary | Secondary |
| --- | --- | --- |
| Region | East US | West US |
| Edition | General Purpose | General Purpose |
| Capacity | 4 vCore | Match primary initially |
| Zone redundancy | Enabled | Enabled |
| Backup | Azure SQL automated backup policy | Regional copy as governed by the service/failover group |
| Replication | SQL failover group | Geo-replicated read/write secondary |
| Security | Azure AD-only authentication if operationally supported | Microsoft Entra authentication and least privilege |
| Client endpoint | Failover-group listener | The same listener remains available after failover |


Create two logical SQL servers in East US and West US. Create the primary database and add both servers and the database to a SQL failover group. Enable group-level read-write endpoint and configure read-write failover policy based on grace period and automatic failover where requirements permit.

When application failover is approved, update or confirm that the application uses the failover-group listener endpoint rather than a server-specific hostname. The application should use Microsoft Entra managed identity and short-lived credentials where supported.

## 6.2 Azure Blob Storage

Use Standard GZRS or RA-GZRS for educational content where it is available. GZRS synchronously replicates data across three availability zones in the primary region and asynchronously copies it to a paired secondary region. RA-GZRS additionally provides read access to secondary data.


| Decision | Recommendation |
| --- | --- |
| Primary redundancy | ZRS or GZRS |
| Geo-protection | GZRS / RA-GZRS |
| Account type | General-purpose v2 |
| Access tier | Hot for active content |
| Access control | Microsoft Entra RBAC and private endpoint or approved firewall |
| Retention | Soft delete and versioning enabled for versioned content |
| Cost control | Lifecycle policy for cold/inactive content |


 # 7. Azure Front Door Configuration

1.  Create an Azure Front Door Premium profile.
2.  Create an endpoint, for example edtechplatform-contoso-<suffix>.azurefd.net.
3.  Add a WAF policy in prevention mode for the endpoint, as suitable.
4.  Create an origin group containing East US and West US origins.
5.  Add both App Service hosts as origins.
6.  Set equal weights for active-active testing or priority 1/2 for active-passive operation.
7.  Configure probe protocol HTTPS, probe path /health, interval 30 seconds and an appropriate timeout.
8.  Create a route that forwards all methods and forwards the host where required.
9.  Add TLS/HTTPS redirect and caching for static content.
10.  Validate regional failover by stopping or deallocating a test origin and observing automatic routing.

WAF, caching and private origins have separate configuration requirements. Private Link requires the Front Door Premium tier and origin support. Publicly reachable origins with HTTPS and WAF is an acceptable baseline for a teaching deployment.

 # 8. Monitoring and Alerting

## 8.1 Diagnostic Data


| Service | Data source | Recommended settings |
| --- | --- | --- |
| Front Door | Access logs, WAF logs, health probe events | Send to Log Analytics; retain according to policy |
| App Service | App logs, HTTP logs, application traces, performance counters | Application Insights and diagnostic settings |
| Azure SQL | SQLInsights, metrics, SQL security audit logs | Query performance and latency metrics |
| Blob Storage | Storage analytics and resource logs | Track latency, availability and authorization failures |
| Platform | Activity Log | Alerts for changes and security-relevant operations |


## 8.2 Proposed Alert Rules


| Alert | Metric / condition | Severity | Action |
| --- | --- | --- | --- |
| App CPU high | CPU percentage &gt; 80% for 10 minutes | Warning | Autoscale, notify operations |
| App HTTP failures | 5xx percentage &gt; 5% for 5 minutes | Critical | Page operations; inspect application logs |
| App response latency | P95 response time &gt; 2 seconds for 10 minutes | Warning | Investigate SQL, network and code |
| SQL DTU/vCore utilization | CPU &gt; 80% for 10 minutes | Warning | Scale or optimize queries |
| SQL connection failures | Failed connection count threshold exceeded | Critical | Validate listener, firewall and credentials |
| SQL replica health | Failover group healthy state = false | Critical | Page operations; begin DR process |
| Front Door origin unavailable | Healthy origin percentage below 100% | Critical | Validate app health and regional deployment |
| Storage availability | Availability below 99.9% | Critical | Investigate storage account and network |
| Autorecovery | App restart or health failure | Informational/Warning | Capture logs and verify dependencies |


## 8.3 Dashboard Layout

-   Top-left: Front Door availability, origin health and requests.
-   Top-right: App Service requests, 5xx response count and P95 latency.
-   Middle-left: App Service CPU, memory and active instance count.
-   Middle-right: SQL CPU, DTU/vCore utilization and connections.
-   Bottom: storage availability, latency and failed connections.
-   Footer: recent Azure Activity Log operations and active alerts.

Recommended dashboard name: EdTech-Resiliency-Dashboard. A screenshot of this dashboard and screenshots of each alert rule are required Azure portal evidence.

 # 9. Disaster Recovery and Failover

## 9.1 Recovery Objectives


| Objective | Target | Verification |
| --- | --- | --- |
| RTO | Within 1 hour | Timed regional failover exercise |
| RPO | Within 15 minutes | Measure SQL and storage replication where supported |
| SQL availability | Automatic where policy permits | Failover group listener test |
| Traffic availability | Front Door reroutes to healthy origin | Origin-health and route test |


## 9.2 Manual Failover Procedure

1.  Declare an incident and establish an incident lead.
2.  Confirm that East US is unavailable or that the impact exceeds the recovery threshold.
3.  Check application health, SQL replication state and failover-group synchronization.
4.  Teminarily shift Front Door origin priority to West US.
5.  Initiate SQL failover-group planned or forced failover from the Azure portal or CLI.
6.  Validate the SQL listener and application connectivity.
7.  Run critical smoke tests: login, course loading, enrolment, submission and payment-independent content.
8.  Update or confirm DNS, application settings and managed identities.
9.  Notify stakeholders and open monitoring for five minutes or the approved stabilization period.
10.  Record RTO, RPO, errors and any manual steps.

## 9.3 Automatic Failover

Configure SQL failover-group automatic failover when the SQL outage policy permits it. Automatic failover should use a grace period appropriate to the organization. Azure Front Door can automatically stop routing traffic to origins that fail health checks. Application and database failovers must be coordinated; SQL automatic failover alone does not automatically repair application configuration.

## 9.4 Failback

Do not fail back until East US is healthy and data is reconciled. Reverse or re-establish replication, validate test traffic, switch Front Door priority back to East US, and perform another smoke test before declaring service restored.

 # 10. Security and Identity

-   Use Microsoft Entra ID for identities and managed identities for Azure resource access.
-   Use RBAC with least-privilege roles; avoid shared passwords and connection strings.
-   Store secrets in Azure Key Vault and rotate credentials regularly.
-   Enable HTTPS-only, TLS 1.2 or later, WAF and appropriate caching headers.
-   Restrict SQL networking to private endpoint or Azure-hosted application access rules.
-   Use private endpoints and approved network integration where data sensitivity requires it.
-   Enable Defender for Cloud and address critical recommendations.
-   Protect against data loss with SQL backups, Blob soft delete and Blob versioning.

 # 11. Deployment Procedure

The included main.bicep template creates a representative baseline for East US and West US: two App Service plans and apps, SQL logical servers and database, SQL failover group, two storage accounts and Azure Front Door. Parameterize names and confirm SKUs before deployment.

1.  Sign in: az login
2.  Create a resource group: az group create --name rg-edtech-dr --location eastus
3.  Set secure parameters for SQL administrator or prefer Microsoft Entra authentication.
4.  Deploy: az deployment group create --resource-group rg-edtech-dr --template-file main.bicep --parameters @main.parameters.json
5.  Review preview and deployment output: az deployment group what-if --resource-group rg-edtech-dr --template-file main.bicep --parameters @main.parameters.json
6.  Deploy and record resource IDs.

The template is an infrastructure baseline and must be adapted for private networks, custom domains, Key Vault, DNS, application settings and subscription-specific policies.

 # 12. Validation and Acceptance Criteria


| Test | Procedure | Expected result |
| --- | --- | --- |
| Zone resilience | Observe App Service instances across zones | Minimum three instances distributed across zones |
| SQL zone redundancy | Inspect SQL database configuration | Zone redundancy enabled |
| Blob redundancy | Inspect storage account SKU | GZRS or ZRS confirmed |
| Front Door routing | Access Front Door endpoint | Response delivered from healthy origin |
| Origin removal | Stop or mark primary test origin unhealthy | Traffic transitions to West US |
| SQL replication | Inspect failover group replication state | Healthy and synchronized |
| SQL failover | Run planned failover in test window | Listener redirects reads/writes; app passes smoke test |
| Alerts | Trigger test thresholds or use test action group | Alert arrives through approved channel |
| Rollback | Restore primary after test | Primary becomes primary after validation |
| Security | Review Defender and RBAC | No unresolved critical findings |


 # 13. Bicep Deployment Template

The following companion files are included with this report:

-   main.bicep — infrastructure baseline
-   main.parameters.json — deployment parameter example

A summary of the template structure is below.


| Resource | Purpose |
| --- | --- |
| App Service plans and apps | Zone-redundant compute in East US and West US |
| SQL servers and database | Zone-redundant relational primary and failover secondary |
| SQL failover group | Cross-region database replication and listener |
| Storage accounts | ZRS/GZRS educational content storage |
| Front Door profile and endpoint | Global routing and health-aware origin selection |
| Action group | Alert notification routing placeholder |


Deployment caveats: update the Front Door profile SKU to Premium if private origins or Premium-only features are required. Confirm that SQL zone redundancy is supported for the chosen capacity and region. Validate App Service zone-redundant deployment and the exact P1v3 capacity through the portal or az provider show.

 # 14. Operational Runbook

## 14.1 Daily

-   Review active alerts and dashboard availability.
-   Check SQL CPU, storage, latency and app errors.
-   Check backup and replication state.

## 14.2 Weekly

-   Review autoscale events and cost anomalies.
-   Review unused resources and diagnostic log consumption.
-   Validate that alerts notify the correct responder.

## 14.3 Quarterly

-   Run a failover exercise.
-   Review WAF blocks and false positives.
-   Test application recovery and rollback.
-   Review region/SKU availability, reserved capacity and cost.

 # 15. Limitations and Future Improvements

-   Live resource provisioning and screenshot collection require access to an Azure subscription.
-   Pricing and region/SKU availability should be confirmed at deployment time.
-   Database and application RTO/RPO values are design targets, not measured until failover testing.
-   Private networking and custom domains are not fully provisioned in the illustrative template.
-   Local caching, CDN, application-level idempotency and database transaction compatibility require application testing.
-   A future review can add a database read replica for reporting workloads and split write/read traffic.

 # 16. Submission Evidence Checklist


| Evidence | What to capture | Status |
| --- | --- | --- |
| Architecture diagram | Image or export of Figure 1 | Included |
| Region and SKU configuration | Portal overview pages and resource configuration | Steps included; live screenshot to capture |
| App Service zone redundancy | Overview and configuration showing 3 instances | Steps included |
| SQL zone redundancy | Compute and storage or SQL configuration page | Steps included |
| Storage redundancy | Storage account Overview/Configuration | Steps included |
| Front Door profile | Endpoint, origins and health probe settings | Steps included |
| Azure Monitor dashboard | Custom dashboard after resources are deployed | Layout specified |
| Alert rules | Screenshots of CPU, 5xx, SQL latency and origin-health rules | Rules specified |
| Failover test | Before, during and after failover screenshots | Procedure specified |
| Deployment template | main.bicep and parameter file | Included |
| Shareable report | DOCX, PNG/SVG and Bicep in project folder | Included |


# Conclusion

The proposed architecture combines zone-level resiliency inside East US and West US with global traffic routing through Azure Front Door. App Service, Azure SQL and Blob Storage are configured for independent failure protection, and SQL failover-group and Front Door health checks provide clear regional recovery mechanisms.

The design is suitable for an EdTech platform that requires high availability but does not justify avoidable Kubernetes complexity. Approval should remain conditional on subscription region/SKU availability, application load testing, database compatibility, private-network requirements, measured RTO/RPO and successful failover exercises.

# References

Microsoft Learn — Azure App Service zone redundancy

Microsoft Learn — Azure SQL Database business continuity and zone redundancy

Microsoft Learn — Azure SQL Database failover groups

Microsoft Learn — Azure Storage redundancy and GZRS

Microsoft Learn — Azure Front Door origin health and routing

Microsoft Learn — Azure Monitor metrics, logs and alerts

Microsoft Learn — Azure Well-Architected Framework reliability

Microsoft Learn — Azure region pairs