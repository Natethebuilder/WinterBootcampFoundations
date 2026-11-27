<#
.SYNOPSIS
    Shows one participant the sign-in details they need for the Foundations setup.

.DESCRIPTION
    Agentic Data Engineering Foundations is a setup session: participants install and sign in to the
    bootcamp tooling on their own Windows machines. The lab deploys nothing to Azure or Fabric.

    The MicroHack platform runs this script once per participant, after it has created the lab
    account, assigned its license group and created an empty resource group. The script creates no
    resources and makes no Azure or Fabric API calls. It emits exactly two HackboxCredential entries,
    Lab tenant ID and Fabric portal, and fails, before emitting anything, only when it cannot read the
    lab tenant ID. See README.md in this folder.
#>
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('subscription','resourcegroup','resourcegroup-with-subscriptionowner')]
    [string]$DeploymentType,

    [Parameter(Mandatory=$true)]
    [string]$SubscriptionId,

    [string]$ResourceGroupName = "",

    [string[]]$PreferredLocation = @(),

    [string[]]$AllowedEntraUserIds = @()
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$fabricPortalUrl = 'https://app.fabric.microsoft.com'

function Write-LabLog {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
        Justification = 'The platform job log captures host output; the output stream carries only credentials.')]
    param([Parameter(Mandatory)][string]$Message)
    Write-Host "[deploy-lab] $Message"
}

function Test-LabGuid {
    param([string]$Value)
    $parsed = [guid]::Empty
    return [guid]::TryParse($Value, [ref]$parsed)
}

$labScope = "Deployment type '{0}', subscription {1}, resource group '{2}', regions '{3}'." -f
    $DeploymentType, $SubscriptionId, $ResourceGroupName, ($PreferredLocation -join ', ')
Write-LabLog "$labScope Foundations deploys nothing to Azure or Fabric; it only emits sign-in details."

# Validate the platform inputs here: the param block stays exactly as the platform contract documents it.
# The entries are the same for every participant, so the script only checks that the platform passed one.
$participantIds = @($AllowedEntraUserIds | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
if ($participantIds.Count -eq 0) {
    Write-Warning 'AllowedEntraUserIds is empty. The dashboard entries do not depend on it, so the script continues.'
}

try { $tenantId = [string](Get-AzContext).Tenant.Id } catch { $tenantId = '' }
if (-not (Test-LabGuid $tenantId)) {
    throw 'No Az context with a tenant ID. The platform signs in Az PowerShell before this script runs; for a local test, run Connect-AzAccount first.'
}
Write-LabLog "Lab tenant $tenantId."

# Dashboard entries, emitted once every value is known.
@{ HackboxCredential = @{
        name  = 'Lab tenant ID'
        value = $tenantId
        note  = 'Use it with az login --tenant and fab auth login --tenant, signed in as your lab account.'
    }
}
@{ HackboxCredential = @{
        name  = 'Fabric portal'
        value = $fabricPortalUrl
        note  = 'Sign in with your lab account.'
    }
}
