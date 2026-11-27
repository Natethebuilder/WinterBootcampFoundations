# Lab automation: sign-in details for the Foundations setup

This folder makes Agentic Data Engineering Foundations deployable by the MicroHack platform. It
follows the
[MicroHack lab automation contract](https://github.com/microsoft/MicroHack/blob/main/99-MicroHack-Template/labautomation/README.md).
The platform publishes neither this folder nor its files to participants or coaches.

Foundations is a setup session. Participants install GitHub Copilot CLI, the Azure, GitHub and
Fabric CLIs, skills and MCP servers on their own Windows machines, and sign in with their lab
account. **The lab deploys no Azure or Fabric resources**: the participant's resource group stays
empty, and nothing is created in Fabric. Each later bootcamp lab provisions what it needs while it
deploys.

| File | Purpose |
| --- | --- |
| `lab-defaults.json` | Platform settings: resource-group scope, 100 labs per subscription, license group, cost, quality and content preparation. |
| `deploy-lab.ps1` | Once per participant: emits the Lab tenant ID and Fabric portal dashboard entries. Creates nothing. |
| `tests/Invoke-OfflineChecks.ps1` | Offline checks of the hook, `lab-defaults.json`, `installCopilot.ps1` and the published links. |

There is no `shared-deploy-lab.ps1`, Bicep template or OpenTofu module: there is nothing to share or
deploy.

## What each participant gets

```mermaid
flowchart LR
    P[MicroHack platform] --> U[Lab account<br/>Microsoft 365 E5]
    P --> R[Empty resource group<br/>participant: Owner]
    P --> D[deploy-lab.ps1] --> H[Dashboard: Lab tenant ID,<br/>Fabric portal]
```

1. **Lab account.** The platform creates one Entra user per participant in the lab tenant and shows
   its sign-in details on the dashboard. Participants use it for Azure CLI, the Fabric CLI and the
   Fabric portal, and for Rayfin in later labs.
2. **Microsoft 365 E5**, from the `M365-E5-Users` group. It includes Power BI Pro.
3. **An empty resource group.** With `deploymentType: resourcegroup` the platform creates it and
   makes the participant its Owner and Reader on the subscription. Foundations places nothing in it;
   `az login` simply lists that subscription.
4. **Dashboard entries** from `deploy-lab.ps1`:

| Name | Value | Note |
| --- | --- | --- |
| `Lab tenant ID` | `(Get-AzContext).Tenant.Id` | Use it with az login --tenant and fab auth login --tenant, signed in as your lab account. |
| `Fabric portal` | `https://app.fabric.microsoft.com` | Sign in with your lab account. |

The platform adds its own entries, such as the lab account's sign-in details. The participant
content refers to the two names above, so keep them in sync if you rename one.

`deploy-lab.ps1` validates its inputs in the script body, because the param block matches the
platform contract exactly. It reads the tenant ID from the Az context the platform signed in, and
emits both entries. It warns, without failing, when `AllowedEntraUserIds` is empty, because the
entries are the same for every participant. It fails, before emitting anything, only when there is
no Az context with a tenant ID. It makes no Azure, Fabric or Microsoft Graph call, so reruns emit
the same values.

## `lab-defaults.json`

| Setting | Value | Why |
| --- | --- | --- |
| `deploymentType` | `resourcegroup` | The lab needs no subscription-scoped access. |
| `labsPerSubscription` | `100` | The schema maximum. A lab's only footprint is one empty resource group and two role assignments, far below the per-subscription limits of 980 resource groups and 4,000 role assignments, with no compute or Fabric quota. A lower value only spreads the same empty groups across more pool subscriptions. |
| `groups` | `["M365-E5-Users"]` | Microsoft 365 E5 for each lab account. Never `GHCPUsers`: organizers arrange GitHub Copilot seats separately. |
| `preferredLocation` | `swedencentral` | Only places each lab's empty resource group. |
| `estimatedDailyCostsUsd` | `1` | Nothing billable is deployed. The platform treats values below 1 as 25. |
| `estimatedSharedDeploymentDailyCostsUsd` | `0` | No shared deployment. |
| `Quality` | `Testing` | Content imported from repositories other than `microsoft/MicroHack` is labelled Testing anyway. |
| `contentPreparation` | ZIP-download banners off | Participants fetch the installer and prompt by URL, so the download ZIPs hold nothing they need. The parent Readme banners stay on. |

The platform adds the `M365-E5-Users` license surcharge to its cost forecast. GitHub Copilot seats
are arranged separately, so the forecast does not include them.

## Prerequisites

### Lab accounts and licenses

The platform creates the lab accounts and assigns `M365-E5-Users`, which gives each one Microsoft
365 E5, including Power BI Pro. Foundations itself only needs the lab account to sign in to Azure
and Fabric; later labs use Power BI Pro for their Power BI content.

### GitHub Copilot seats

Every challenge runs in GitHub Copilot CLI, so each participant needs a GitHub account with an
active Copilot seat. Organizers arrange these seats separately: the platform neither assigns a seat
nor includes one in its cost forecast. Before the event:

- Give every participant a seat. Participants sign in to Copilot CLI and GitHub CLI with the GitHub
  account that holds it, and use their lab account only for Azure, Fabric and Rayfin.
- Confirm that the policies of the organization or enterprise that owns the seats allow Copilot CLI,
  plugins from the public `microsoft/azure-skills`, `microsoft/skills-for-fabric` and
  `microsoft/rayfin` marketplaces, and MCP servers.
- Challenge 2 suggests allow-all mode (`/allow-all on`) for the setup prompt only. If the seat
  policy disables it, participants approve each step instead; the challenge says so.

### Sign-in requirements in the lab tenant

Participants sign in with the lab account from their own, unmanaged Windows machines, using Azure
CLI (`az login --tenant`), the Fabric CLI (`fab auth login --tenant`, or `fab auth login
--azure-cli` to reuse the Azure CLI sign-in) and the Fabric portal in a browser.

- **Fabric tenant settings: none.** Any Fabric user can sign in with the Fabric CLI and list the
  workspaces they can access with `fab ls`, which is all Foundations does. The developer settings,
  such as *Service principals can call Fabric public APIs*, apply only to service principals.
  Foundations creates no Fabric items, so it doesn't need *Users can create Fabric items* either;
  later labs document the settings they need.
- **Conditional Access.** No policy may block the lab users' sign-ins from unmanaged devices, for
  example by requiring a compliant or Microsoft Entra joined device, for Azure CLI, the Fabric CLI
  or Microsoft Fabric. A blocked sign-in fails with `AADSTS53003`.
- **First sign-in.** If the lab accounts must change their password or register a sign-in method,
  participants do it in the browser before running the setup prompt. Challenge 2 starts with a
  Fabric portal sign-in for this reason.
- **User consent.** The Fabric CLI signs in through its own public client application. If the
  tenant restricts user consent and participants see *Need admin approval* (`AADSTS65001` or
  `AADSTS90094`), an administrator consents once for the tenant. Until then,
  `fab auth login --azure-cli` works, because it reuses the Azure CLI token.

### Network

Participants' machines need to reach GitHub, the WinGet source, nodejs.org, PyPI, the npm registry,
Microsoft Learn, Microsoft Entra sign-in, Azure Resource Manager and Microsoft Fabric.

## Local testing

The hook deploys nothing, so a local run is free. Use the
[`adminpwsh`](https://github.com/qxsch/adminpwsh) image from this folder:

```powershell
docker run -it -v "${PWD}:/app" --rm "ghcr.io/qxsch/adminpwsh:latest"
```

Inside the container, sign in and run the hook:

```powershell
Connect-AzAccount -UseDeviceAuthentication
cd /app
./deploy-lab.ps1 -DeploymentType resourcegroup -SubscriptionId (Get-AzContext).Subscription.Id `
    -ResourceGroupName 'not-used' -PreferredLocation swedencentral `
    -AllowedEntraUserIds '<object ID of a lab user>'
```

It prints two `HackboxCredential` hashtables: `Lab tenant ID` with your tenant's ID, and
`Fabric portal`.

## Offline checks

`tests/Invoke-OfflineChecks.ps1` needs PowerShell 7.4 or later, installs nothing and calls no
service:

```powershell
pwsh ./labautomation/tests/Invoke-OfflineChecks.ps1 -SchemaPath <local lab-defaults-schema.json> -RequireScriptAnalyzer
```

It checks that every script parses and has no PSScriptAnalyzer findings, that `installCopilot.ps1`
is Windows PowerShell 5.1 compatible, that the hook's param block is identical to the contract, and
that `lab-defaults.json` has the values above and passes the platform schema. It runs the hook
against mocks, and the installer's helpers and whole runs against a mocked winget and fake node,
npm, copilot and pwsh commands; the whole runs need macOS or Linux. It also resolves every relative
Markdown link and anchor, with exact case, in simulated participant and coach copies.

## Cleanup after the event

The platform deletes each lab's resource group, which is empty. Foundations leaves nothing else in
Azure or Fabric. The tools stay on the participants' machines for the rest of the bootcamp.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `No Az context with a tenant ID` in the job log | A local test without `Connect-AzAccount` | Sign in, then rerun |
| `AllowedEntraUserIds is empty` warning | A local test without a participant | None; the entries don't depend on it |
| Participants get `AADSTS53003` | Conditional Access blocks unmanaged devices | Exclude the lab users from that policy, or scope it differently |
| Participants see *Need admin approval* on `fab auth login` | User consent is restricted | Consent for the tenant, or have participants use `fab auth login --azure-cli` |

## Validation status

`Quality` is `Testing`. The hook parses, passes PSScriptAnalyzer and matches the documented
parameter block, and the offline checks pass. The lab tenant's sign-in settings, licenses and
dashboard have not yet been proven together: run a pilot with one lab account before the event.
