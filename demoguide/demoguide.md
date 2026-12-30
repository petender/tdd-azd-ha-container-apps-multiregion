# HA Container Apps Multi-Region — Demo Runbook

> **Audience**: Cloud architects and reliability engineers evaluating HA/DR patterns for container workloads
> **Duration**: 50–60 minutes (full walkthrough with failover simulation)
> **Industry**: Manufacturing / Automotive
> **Architecture**: Active-passive multi-region with Azure Front Door routing

> [!WARNING]
> `azd up` installs PostgreSQL 18 with streaming replication, but the Windows
> installation has not yet been validated in a live deployment. Rehearse the
> whole walkthrough, including database failover, before presenting.

---

## Quick Reference

| Item | Value |
|------|-------|
| **Front Door Endpoint** | `azd env get-value frontDoorEndpoint` |
| **Primary Container App** | `azd env get-value primaryContainerAppFqdn` |
| **Secondary Container App** | `azd env get-value secondaryContainerAppFqdn` |
| **Resource Group** | `rg-ha-container-apps-multiregion` |
| **Subscription** | `<current azd subscription>` |
| **Primary Region** | East US 2 |
| **Secondary Region** | West US 3 |
| **azd Environment** | `ha-container-apps-multiregion` |

The table shows the default deployment pair. For another supported pair, set `AZURE_LOCATION` and
`AZURE_SECONDARY_LOCATION` before `azd up`; the two values must be different.

---

## Pre-Demo Setup (10 min before you go live)

### 1. Verify Front Door health

```powershell
$afdEndpoint = "$(azd env get-value frontDoorEndpoint)"
Invoke-WebRequest -Uri $afdEndpoint -UseBasicParsing -TimeoutSec 30 | Select-Object StatusCode
```

Expected: `200`

### 2. Verify primary Container App directly

```powershell
$primaryApp = "https://$(azd env get-value primaryContainerAppFqdn)"
Invoke-WebRequest -Uri $primaryApp -UseBasicParsing -TimeoutSec 30 | Select-Object StatusCode
```

Expected: `200`

### 3. Verify health endpoints

```powershell
@($afdEndpoint, $primaryApp) | ForEach-Object {
    $r = Invoke-WebRequest -Uri "$_/healthz" -UseBasicParsing -TimeoutSec 15 -ErrorAction SilentlyContinue
    "$_ => $($r.StatusCode)"
}
```

### 4. Browser tabs to open

| Tab | URL | Purpose |
|-----|-----|---------|
| 1 | Azure Portal → `rg-ha-container-apps-multiregion` | Resource overview |
| 2 | Azure Portal → Front Door profile | Routing and failover config |
| 3 | Azure Portal → Primary Container App | Scaling and health |
| 4 | Front Door endpoint (live app) | End-user experience |
| 5 | Azure Portal → Container Registry | Geo-replication |

### 5. Ensure secondary region is warm

```powershell
# The secondary Container App should respond (even if not receiving Front Door traffic)
$secondaryApp = "https://$(azd env get-value secondaryContainerAppFqdn)"
Invoke-WebRequest -Uri $secondaryApp -UseBasicParsing -TimeoutSec 30 -ErrorAction SilentlyContinue | Select-Object StatusCode
```

---

## Section 1: Resource Group Overview (5 min)

### What to Show

Navigate to the Azure Portal and open the resource group `rg-ha-container-apps-multiregion`.

<img src="images/resource-group-overview.png" alt="Resource Group Overview" style="width:70%;" />

### Steps

1. Open **Azure Portal** → **Resource groups** → `rg-ha-container-apps-multiregion`
2. Point out the resource list showing resources spanning **two regions**
3. Highlight the resource types: Container Apps, Container Environments, VMs, VNets, Front Door, ACR, Key Vault
4. Click **Deployments** to show successful Bicep deployment history

### Talking Points

- "This single resource group contains a complete multi-region HA setup — both active and passive regions are managed together for operational simplicity."
- "Notice how we have paired resources: two Container App environments, two VMs, two VNets — one per region."
- "Azure Developer CLI (azd) deployed everything from a single `azd up` command using Bicep with Azure Verified Modules."

---

## Section 2: Container Apps Multi-Region Setup (10 min)

### What to Show

Open the primary Container App and show its configuration, then compare with the secondary.

<img src="images/container-app-primary-overview.png" alt="Primary Container App Overview" style="width:70%;" />

### Steps

1. Navigate to **Container App** → `ca-haca-hacontaine` (East US 2)
2. Show **Overview** — running state, revision, ingress FQDN
3. Click **Scale and replicas** → show min replicas = 1 (always warm)
4. Click **Containers** → show the .NET 10 container image from ACR
5. Click **Ingress** → show external ingress with HTTPS on port 443
6. Navigate to **Container App** → `ca-haca-sec-hacontai` (West US 3)
7. Show **Scale and replicas** → min replicas = 0 (scales to zero when idle)

### Talking Points

- "The primary in East US 2 has a minimum of 1 replica to eliminate cold starts — critical for manufacturing operations that run 24/7."
- "The secondary in West US 3 scales to zero when not receiving traffic, keeping costs near $0 for the passive region."
- "Both apps use the same container image from our geo-replicated ACR — a new deployment automatically reaches both regions."
- "Container Apps Consumption plan means we only pay for actual vCPU/memory seconds consumed."

### Key Configuration Comparison

| Setting | Primary (East US 2) | Secondary (West US 3) |
|---------|--------------------|-----------------------|
| Min Replicas | 1 | 0 |
| Max Replicas | 10 | 10 |
| Scale Rule | HTTP concurrency (100) | HTTP concurrency (100) |
| Health Probe | `/healthz` | `/healthz` |

---

## Section 3: Azure Front Door Configuration and Failover (10 min)

### What to Show

Open the Front Door profile and demonstrate the routing, origin groups, and health probe configuration.

<img src="images/front-door-overview.png" alt="Azure Front Door Overview" style="width:70%;" />

### Steps

1. Navigate to **Front Door and CDN profiles** → `afd-ha-containerapp-ha-container-apps-multiregion`
2. Show **Overview** — endpoint hostname, provisioning state
3. Click **Endpoint** → show the FQDN (this is what users hit)
4. Click **Origin groups** → show the origin group with two origins
5. Show **Origin 1**: Primary Container App FQDN, Priority = 1, Weight = 1000
6. Show **Origin 2**: Secondary Container App FQDN, Priority = 2, Weight = 1000
7. Click **Health probes** → show probe path `/healthz`, interval 30s, protocol HTTPS
8. Click **Routes** → show the default route matching `/*`

### Talking Points

- "Azure Front Door uses Anycast — users worldwide connect to the nearest Microsoft POP, then traffic routes to the highest-priority healthy origin."
- "Priority-based routing means ALL traffic goes to East US 2 (priority 1). West US 3 (priority 2) only receives traffic if the primary fails health probes."
- "Health probes run every 30 seconds. If 3 consecutive probes fail, Front Door marks the origin as unhealthy and fails over — typically within 60 seconds."
- "This is true active-passive: the passive region has zero cost when healthy, but is ready to absorb full traffic instantly."

### Failover Architecture Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                    Azure Front Door (Global)                  │
│              afd-ha-containerapp-*.azurefd.net               │
│                                                              │
│  Health Probes: GET /healthz every 30s                │
│  Routing: Priority-based (1=Primary, 2=Secondary)           │
└──────────────────────┬──────────────────────┬───────────────┘
                       │ Priority 1            │ Priority 2
                       ▼                       ▼
         ┌─────────────────────┐  ┌─────────────────────┐
         │   East US 2 (Active) │  │  West US 3 (Passive) │
         │   ca-haca-hacontaine │  │  ca-haca-sec-hacontai │
         │   Min Replicas: 1    │  │  Min Replicas: 0      │
         └─────────────────────┘  └─────────────────────┘
```

---

## Section 4: Container Registry with Geo-Replication (5 min)

### What to Show

Open the Container Registry and show geo-replication configuration.

### Steps

1. Navigate to **Container Registry** → `crhacontainerapphacqxbex6`
2. Show **Overview** — Premium tier, Login server
3. Click **Geo-replications** → show replication to both East US 2 and West US 3
4. Click **Repositories** → show the .NET 10 app image with tags

### Talking Points

- "ACR Premium with geo-replication means each region pulls images locally — no cross-region dependency during failover."
- "If East US 2 goes down entirely, West US 3 Container Apps still pull images from the local ACR replica."
- "This eliminates the registry as a single point of failure in our HA architecture."

---

## Section 5: VM-Based PostgreSQL Data Tier (8 min)

### What to Show

Show the VM infrastructure supporting the PostgreSQL database tier.

### Steps

1. Navigate to one of the **Virtual Machines** in the resource group
2. Show **Overview** — Windows Server 2025, Standard_D4s_v5, running state
3. Show **Networking** → NSG rules restricting port 5432 to Container Apps subnet only
4. Explain the primary/secondary VM topology for data replication
5. Show **Disks** → Premium SSD P30 for database storage

### Talking Points

- "`azd up` installs PostgreSQL on both Windows Server 2025 VMs through Azure Run Command."
- "The D4s_v5 gives us 4 vCPU and 16 GB RAM — enough for PostgreSQL shared_buffers and connection pooling."
- "NSG rules ensure only the Container Apps subnets and the peer database can reach port 5432 — no public database access."
- "Replication is asynchronous and uses TLS, so a failover can lose the most recent transactions."

### Data Replication Pattern

| Aspect | Primary VM (East US 2) | Secondary VM (West US 3) |
|--------|----------------------|--------------------------|
| Role | Read-Write | Read-Only Replica |
| Replication | Source | Streaming Replication (asynchronous) |
| RPO | — | Depends on replication lag |
| Promotion | N/A | Manual (`scripts/Invoke-PostgresFailover.ps1`) |

---

## Section 6: Networking and Security (5 min)

### What to Show

Show the VNet topology and security controls.

### Steps

1. Navigate to **Virtual Networks** → show VNet in East US 2
2. Show **Subnets** — Container Apps subnet, VM subnet, private endpoints subnet
3. Navigate to **NSG** → show inbound rules (deny all except Container Apps → PostgreSQL)
4. Navigate to **Key Vault** → `kv-haca-hacqxbex6`
5. Show **Access configuration** → RBAC authorization model
6. Show the Container App **Secrets** → the `postgres-connection` secret

### Talking Points

- "Network segmentation is key — Container Apps and VMs are in separate subnets with NSG-enforced boundaries."
- "Key Vault stores all secrets (connection strings, certificates) with RBAC access — no hardcoded credentials."
- "Azure Front Door is the ONLY public entry point. Container Apps have VNet-integrated ingress."
- "TLS 1.2 minimum everywhere — enforced at Front Door, Container Apps, and Key Vault."

---

## Section 7: Monitoring and Observability (7 min)

### What to Show

Show centralized logging and regional telemetry.

### Steps

1. Navigate to **Application Insights** → show the instance for the primary region
2. Click **Application Map** → show the topology: Container App → PostgreSQL VM
3. Click **Live Metrics** → show real-time request rate (generate some traffic first)
4. Navigate to **Log Analytics Workspace** → run a cross-region query:

```kusto
ContainerAppConsoleLogs_CL
| where TimeGenerated > ago(1h)
| summarize count() by ContainerAppName_s, bin(TimeGenerated, 5m)
| render timechart
```

5. Show how both regions report to the same Log Analytics workspace

### Talking Points

- "Each region has its own Application Insights for local APM, but both feed into a single Log Analytics workspace."
- "This gives us unified cross-region visibility — essential for detecting issues before they become outages."
- "Application Map shows the full dependency chain: Front Door → Container App → PostgreSQL."
- "We can correlate failures across regions to distinguish between app bugs and infrastructure issues."

---

## Section 8: Scaling Demonstration (5 min)

### What to Show

Demonstrate auto-scaling behavior of Container Apps under load.

### Steps

1. Open the primary Container App → **Metrics**
2. Show **Replica Count** metric
3. Generate load against the Front Door endpoint:

```powershell
# Simple load test (50 concurrent requests)
1..50 | ForEach-Object -Parallel {
    Invoke-WebRequest -Uri "$(azd env get-value frontDoorEndpoint)/" `
      -UseBasicParsing -TimeoutSec 30 | Out-Null
} -ThrottleLimit 10
```

4. Return to Metrics → observe replica count increasing
5. Show **Scale rules** → HTTP concurrency threshold that triggered scaling

### Talking Points

- "Container Apps auto-scales based on HTTP concurrency — when requests exceed 100 per replica, a new replica spins up."
- "Scale-out happens in seconds, not minutes. Container Apps uses KEDA under the hood."
- "Maximum 10 replicas protects against runaway scaling costs while handling shift-change traffic spikes."
- "In the passive region, scale-from-zero means the first request after failover takes ~3-5 seconds, then subsequent requests are instant."

---

## Section 9: Failover Simulation (10 min)

### What to Show

Simulate a regional failure and demonstrate automatic Front Door failover.

### Steps

1. Open a browser tab continuously polling the Front Door endpoint:

```powershell
# Continuous health check (runs until Ctrl+C)
while ($true) {
    $start = Get-Date
    try {
        $r = Invoke-WebRequest -Uri "$(azd env get-value frontDoorEndpoint)/healthz" `
          -UseBasicParsing -TimeoutSec 10
        $latency = ((Get-Date) - $start).TotalMilliseconds
        "[$(Get-Date -Format 'HH:mm:ss')] Status: $($r.StatusCode) | Latency: $([int]$latency)ms"
    } catch {
        "[$(Get-Date -Format 'HH:mm:ss')] ❌ FAILED: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds 5
}
```

2. **Simulate failure**: Scale primary Container App to 0 replicas

```powershell
az containerapp update `
  --name ca-haca-hacontaine `
  --resource-group rg-ha-container-apps-multiregion `
  --min-replicas 0 --max-replicas 0
```

3. Observe the health check output — expect failures for ~60 seconds
4. Front Door detects unhealthy origin and routes to secondary
5. Health checks resume with `200` responses (now served by West US 3)
6. Show Front Door **Health probe status** in Portal — primary marked unhealthy

### Recovery Steps

```powershell
# Restore primary region
az containerapp update `
  --name ca-haca-hacontaine `
  --resource-group rg-ha-container-apps-multiregion `
  --min-replicas 1 --max-replicas 10
```

7. Wait ~60 seconds for health probes to pass
8. Front Door automatically routes back to primary (priority 1)

### Talking Points

- "We simulated a regional failure by scaling the primary to zero — in reality, this could be a full region outage."
- "Front Door detected the failure within 60 seconds through health probe failures and rerouted ALL traffic to West US 3."
- "Users experienced a brief interruption (~30-60 seconds) but the app came back without any manual intervention."
- "Recovery is equally automatic — once the primary is healthy, Front Door prefers it again due to priority routing."
- "RTO of ~60 seconds meets our 15-minute target with significant margin."

### Optional: Database Failover (run last)

This is one-way; redeploy to reset the demo. From the project folder:

```powershell
./scripts/Invoke-PostgresFailover.ps1
```

The script fences and deallocates the old primary before promoting the standby. Both apps return 503 on `/healthz`
during the outage and reconnect to the new primary without configuration changes.

---

## Section 10: The Running Application (5 min)

### What to Show

Open the live application through the Front Door endpoint to show the manufacturing/automotive demo.

<img src="images/webapp-homepage.png" alt="Web Application Homepage" style="width:70%;" />

### Steps

1. Open the URL returned by `azd env get-value frontDoorEndpoint`.
2. Show the manufacturing dashboard with production line metrics
3. Navigate through the application pages — inventory, quality control
4. Point out the response headers showing which region served the request

### Talking Points

- "End users only ever see the Front Door URL — they never interact directly with regional endpoints."
- "The application shows real-time production line data, inventory levels, and quality metrics for an automotive manufacturing floor."
- "The same .NET 10 app runs identically in both regions — no region-specific configuration needed."

---

## Cost Summary

| Component | Monthly Estimate | Notes |
|-----------|-----------------|-------|
| Front Door Standard | ~$350–500 | Base + per-request + data transfer |
| Container Apps (Primary) | ~$100–250 | 1–10 replicas, consumption billing |
| Container Apps (Secondary) | ~$0–50 | Scales to zero when passive |
| Windows VMs (x2) | ~$700–800 | D4s_v5 running 24/7 |
| ACR Premium | ~$170 | Geo-replication included |
| Key Vault, Log Analytics, App Insights | ~$100–150 | Per-GB ingestion + secrets ops |
| VNets, NSGs, Disks | ~$150–200 | Data transfer + Premium SSD |
| **Total** | **~$1,625–$2,480/mo** | Production estimate |

---

## Clean-Up Instructions

### Option 1: Full teardown with azd

```powershell
cd c:\azd-demo-builder-v1\generated-scenarios\ha-container-apps-multiregion
azd down --force --purge
```

This removes all Azure resources including:
- Purges Key Vault (no soft-delete recovery)
- Deletes all VMs and disks
- Removes Front Door and DNS records
- Deletes ACR and all images

### Option 2: Selective cleanup (keep infrastructure, stop compute)

```powershell
# Stop VMs to save cost
az vm deallocate --resource-group rg-ha-container-apps-multiregion --name <primary-vm-name>
az vm deallocate --resource-group rg-ha-container-apps-multiregion --name <secondary-vm-name>

# Scale Container Apps to zero
az containerapp update --name ca-haca-hacontaine --resource-group rg-ha-container-apps-multiregion --min-replicas 0 --max-replicas 0
az containerapp update --name ca-haca-sec-hacontai --resource-group rg-ha-container-apps-multiregion --min-replicas 0 --max-replicas 0
```

### Option 3: Delete resource group directly

```powershell
az group delete --name rg-ha-container-apps-multiregion --yes --no-wait
```

---

## Contingency Playbook

| Issue | Symptom | Resolution |
|-------|---------|------------|
| Front Door returns 503 | Both origins unhealthy | Verify Container Apps are running: `az containerapp show --name ca-haca-hacontaine -g rg-ha-container-apps-multiregion --query "properties.runningStatus"` |
| App shows database errors | PostgreSQL VM stopped or NSG blocking | Use VM **Run command** (RDP is blocked): `Get-Service postgresql*` |
| Cold start in secondary | First request after failover takes >5s | Expected behavior — subsequent requests are fast; min-replicas=0 by design |
| ACR pull failures | 401 or timeout on container start | Verify managed identity assignment: `az containerapp identity show` |
| Front Door not failing over | Primary unhealthy but no redirect | Check health probe path returns 200; verify probe interval and threshold settings |

---

## Appendix: Portal URLs for Manual Screenshot Capture

If automated screenshot capture is unavailable, open these URLs directly:

| Screenshot | Portal URL |
|-----------|------------|
| Resource Group | `https://portal.azure.com/#@/resource/subscriptions/<current azd subscription>/resourceGroups/rg-ha-container-apps-multiregion/overview` |
| Primary Container App | `https://portal.azure.com/#@/resource/subscriptions/<current azd subscription>/resourceGroups/rg-ha-container-apps-multiregion/providers/Microsoft.App/containerApps/ca-haca-hacontaine/containerapp` |
| Front Door Profile | `https://portal.azure.com/#@/resource/subscriptions/<current azd subscription>/resourceGroups/rg-ha-container-apps-multiregion/providers/Microsoft.Cdn/profiles/afd-ha-containerapp-ha-container-apps-multiregion/overview` |
| Container Registry | `https://portal.azure.com/#@/resource/subscriptions/<current azd subscription>/resourceGroups/rg-ha-container-apps-multiregion/providers/Microsoft.ContainerRegistry/registries/crhacontainerapphacqxbex6/overview` |
| Key Vault | `https://portal.azure.com/#@/resource/subscriptions/<current azd subscription>/resourceGroups/rg-ha-container-apps-multiregion/providers/Microsoft.KeyVault/vaults/kv-haca-hacqxbex6/overview` |
| Live Application | `azd env get-value primaryContainerAppFqdn` |
