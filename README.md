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

Set the VM and PostgreSQL passwords in your shell before deployment (PowerShell shown; do not commit them):

```powershell
$env:VM_ADMIN_PASSWORD = "<strong password>"
$env:POSTGRES_ADMIN_PASSWORD = "<strong password>"
$env:POSTGRES_REPLICATION_PASSWORD = "<strong password>"
$env:POSTGRES_APP_PASSWORD = "<strong password>"
$env:POSTGRES_INSTALLER_URL = "<PostgreSQL 18 Windows x64 installer link from EDB>"
$env:POSTGRES_INSTALLER_SHA256 = "<64-character SHA-256 from EDB>"
```

Select the current PostgreSQL **18** Windows x64 installer and matching SHA-256 from the
[official EDB download page](https://www.enterprisedb.com/downloads/postgres-postgresql-downloads).
The script accepts only the EDB HTTPS download host and verifies both the checksum and publisher signature.

PostgreSQL passwords must be 12-64 characters from `A-Z a-z 0-9 ! @ # % * _ + = . -`. Use the same values on every
redeployment; changing them later does not update the database.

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
Azure regions. The .NET 10 application uses PostgreSQL 18 on two Windows Server 2025 VMs with asynchronous
streaming replication. Both apps connect to whichever database is the writable primary.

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
> The Windows installation scripts have not yet been validated in a live Azure
> deployment. Replication settings, app connectivity and promotion were tested
> with Linux PostgreSQL containers only.

### What `azd up` does for the database

1. Adds NAT gateways so the VMs (no public IP) can download PostgreSQL.
2. Runs [`scripts/Install-PostgreSql.ps1`](scripts/Install-PostgreSql.ps1) through Azure Run Command, primary first:
   formats the data disk, verifies the installer signature, installs silently, enables TLS and creates the users,
   database and replication slot.
3. Builds the standby with `pg_basebackup`.
4. Stores the connection string as a Container Apps secret. The app creates the schema and demo data on first start.

Installation and certificate generation use Windows-native tools rather than winget or an extra OpenSSL CLI.
Completed nodes are not rebuilt on redeployment. An interrupted base backup fails closed for manual inspection;
it never deletes database files or rebuilds a potentially promoted node. On failure, check the VM's
`install-postgresql` run command:

```shell
az vm run-command show -g <resource-group> --vm-name <vm> --run-command-name install-postgresql --instance-view
```

The TLS certificate is self-signed: traffic is encrypted, but the server identity is not verified.

### Database failover (manual)

Simulate or confirm loss of the primary, then run this from the project folder (PowerShell 7, `az` and `azd` signed in):

```powershell
./scripts/Invoke-PostgresFailover.ps1
```

It blocks port 5432 on the old primary, deallocates it, then promotes the standby. It stops if the old primary cannot
be confirmed deallocated. The apps reconnect without changes. Recently committed transactions can be lost because
replication is asynchronous. Keep the old VM deallocated; failback is not automated, so use `azd down` and redeploy to
reset the demo. The script sets `POSTGRES_FAILED_OVER=true` in the azd environment so later provisioning keeps the fence.
Do not run `azd up` from a different environment or machine with that setting missing: it could remove the fence.
After `azd down` has deleted both VMs and their disks, run `azd env set POSTGRES_FAILED_OVER false` before redeploying.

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
