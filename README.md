# 🏗️ HA Container Apps Multi-Region

**An in-progress Azure Container Apps demo for an active-passive, two-region architecture with PostgreSQL on Windows Server 2025 VMs and Azure Front Door. Targets automotive manufacturing workloads as a reliability-training demo.**

💪 This template scenario is part of the larger [Microsoft Trainer Demo Deploy Catalog](https://aka.ms/trainer-demo-deploy).

---

## ⬇️ Installation

[Azure Developer CLI - AZD](https://learn.microsoft.com/en-us/azure/developer/azure-developer-cli/install-azd)
When installing AZD, the above the following tools will be installed on your machine as well, if not already installed:

- [GitHub CLI](https://cli.github.com/)
- [Bicep CLI](https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/install)

You need Owner or Contributor access permissions to an Azure Subscription to deploy the scenario.

## 🚀 Deploying the scenario in 4 steps:

1. Create a new folder on your machine.

```shell
mkdir ha-container-apps-multiregion
```

2. Next, navigate to the new folder.

```shell
cd ha-container-apps-multiregion
```

3. Next, run azd init to initialize the deployment.

```shell
azd init -t petender/ha-container-apps-multiregion
```

4. Last, run azd up to trigger an actual deployment.

Set the required PostgreSQL VM administrator password for the azd shell before deployment:

```shell
export VM_ADMIN_USERNAME=azureadmin
export VM_ADMIN_PASSWORD="<strong password>"
```

On PowerShell, use `$env:VM_ADMIN_PASSWORD = "<strong password>"`. Do not commit the value.

```shell
azd env set AZURE_SECONDARY_LOCATION westus3
azd up
```

The secondary region defaults to `westus3`. Set `AZURE_SECONDARY_LOCATION` to another supported region when needed.
The primary and secondary regions must be different, and both must support the availability-zone and Container Apps
features used by this scenario.

⏩ Note: you can delete the deployed scenario from the Azure Portal, or by running `azd down` from within the initiated folder.

## What is the demo scenario about?

This scenario is intended to demonstrate reliability patterns for Azure Container Apps across two configurable
Azure regions. The .NET 10 application needs PostgreSQL; the template currently creates Windows VMs but does
not configure PostgreSQL or replication. Front Door can route to healthy app origins once the data tier is ready.

Key demonstration points: multi-region failover, health probes, auto-scaling, NSG-secured VM database tier, and enterprise reliability patterns for manufacturing workloads.

## 📋 Project Summary

| Property         | Value                          |
| ---------------- | ------------------------------ |
| **Created**      | 2026-05-15                     |
| **Last Updated** | 2026-05-15                     |
| **Primary Region** | eastus2                      |
| **Secondary Region** | westus3                    |
| **Status**       | Template audit complete; live deployment not validated                    |

## 📍 Progress

| Step | Phase         | Status      | Artifact                         |
| ---- | ------------- | ----------- | -------------------------------- |
| 1    | Requirements  | ✅ Complete | `01-requirements.md`             |
| 2    | Architecture  | ✅ Complete | `02-architecture-assessment.md`  |
| 3    | Bicep         | ✅ Complete | `infra/`                         |
| 3b   | Development   | ✅ Complete | `src/HaContainerAppsMultiregion.Web/` |
| 4    | Deployment    | Template | Bicep/.NET locally validated only |
| 5    | Demo Guide    | ⏳ Pending  | `demoguide/`                     |

## 🌐 Deployed Endpoints

| Endpoint | URL |
|----------|-----|
| Primary Container App | `https://$(azd env get-value primaryContainerAppFqdn)` |
| Azure Front Door | `$(azd env get-value frontDoorEndpoint)` |

## 🏗️ Deployed Resources

> [!WARNING]
> The infrastructure provisions two Windows VMs but does not install or
> replicate PostgreSQL, or configure a database connection for either app.
> Database-backed pages and end-to-end regional failover cannot work until
> a database, replication, connectivity, and both app connection strings are
> configured and tested. Front Door health probes remain unhealthy until the
> deployed app can connect to its database.
> The intended database recovery process is manual standby promotion after
> fencing the old primary. Automatic database failover is not implemented.

The app starts without a database but `/healthz` returns 503 until it can reach
a writable PostgreSQL primary with the demo schema. Once a database and secure
connection are configured, initialize an **empty** demo database exactly once,
from a single process with network access and suitable PostgreSQL permissions:

```shell
dotnet HaContainerAppsMultiregion.Web.dll --initialize-db
```

Set `POSTGRESQL_CONNECTION_STRING` securely in that process first; do not put
passwords in source control or azd environment files. Initialization uses EF
Core `EnsureCreated`, is not a migration mechanism, and must not run concurrently.
Both regional apps need their own secure connection configuration. This command
does not install PostgreSQL, configure replication, fence a failed primary, or
promote a standby. Those steps are not yet implemented or validated.

| Resource | Name | Region |
|----------|------|--------|
| Resource Group | `rg-ha-container-apps-multiregion` | East US 2 |
| Container App (Primary) | `ca-haca-hacontaine` | East US 2 |
| Container App (Secondary) | `ca-haca-sec-hacontai` | West US 3 |
| Container Registry | `crhacontainerapphacqxbex6` | East US 2 (geo-replicated) |
| Front Door | `afd-ha-containerapp-ha-container-apps-multiregion` | Global |
| Key Vault | `kv-haca-hacqxbex6` | East US 2 |
| PostgreSQL VM (Primary) | `pgsql-pri-*` | East US 2 |
| PostgreSQL VM (Secondary) | `pgsql-sec-*` | West US 3 |
| VNet (Primary) | `vnet-ha-containerapp-ha-container-apps-multiregion` | East US 2 |
| VNet (Secondary) | `vnet-ha-containerapp-sec-ha-container-apps-multiregion` | West US 3 |

---
