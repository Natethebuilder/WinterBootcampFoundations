<#
.SYNOPSIS
    Makes one participant a Reader, not an Owner, of their resource group, and shows them the sign-in
    details they need for the Foundations setup.

.DESCRIPTION
    Agentic Data Engineering Foundations is a setup session: participants install and sign in to the
    bootcamp tooling on their own Windows machines. The lab deploys nothing to Azure or Fabric.

    The MicroHack platform runs this script once per participant, after it has created the lab
    account, assigned its license group and created an empty resource group with the participant as
    its Owner. The script:
      1. accepts only deploymentType resourcegroup, because the other types make participants Owners
         of the subscription;
      2. removes the participant's Owner, Contributor, User Access Administrator and Role Based Access
         Control Administrator assignments made at exactly that resource group, confirms the removal
         with a bounded wait and makes sure the participant is Reader there;
      3. only then emits exactly two HackboxCredential entries: Lab tenant ID and Fabric portal.
    It changes role assignments only, through the Azure Resource Manager REST API, and fails before
    emitting anything when it cannot. Reruns converge to the same state. See README.md in this folder.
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
$authorizationApiVersion = '2022-04-01'

# Built-in role definition IDs are the same in every tenant. Roles are matched by ID, never by name.
$elevatedRoles = @{
    '8e3af657-a8ff-443c-a75c-2fe8c4bcb635' = 'Owner'
    'b24988ac-6180-42a0-ab88-20f7382dd24c' = 'Contributor'
    '18d7d88d-d35e-4fb5-a5c3-7773c20a72d9' = 'User Access Administrator'
    'f58310d9-a9f6-439a-9e8d-f62e7b41a168' = 'Role Based Access Control Administrator'
}
$readerRoleId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'

$maxRequestAttempts = 5
$maxConfirmAttempts = 12
$confirmDelaySeconds = 5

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

function Invoke-LabArmRequest {
    # Invoke-AzRestMethod with bounded retries for throttling, server errors and transport failures.
    # Every attempt refreshes the platform credential first, as the platform asks for waiting loops.
    param(
        [Parameter(Mandatory)][string]$Method,
        [Parameter(Mandatory)][string]$Path,
        [string]$Payload = ''
    )

    $request = @{ Method = $Method; Path = $Path }
    if ($Payload) { $request.Payload = $Payload }

    for ($attempt = 1; ; $attempt++) {
        $response = $null
        try {
            Update-MhhToken | Out-Null
            $response = Invoke-AzRestMethod @request
            $status = [int]$response.StatusCode
            if ($status -ne 429 -and $status -lt 500) { return $response }
            $problem = "HTTP $status"
        }
        catch {
            if ($attempt -ge $maxRequestAttempts) { throw }
            $problem = $_.Exception.Message
        }
        if ($attempt -ge $maxRequestAttempts) { return $response }

        $delay = [int][Math]::Min(60, 5 * [Math]::Pow(2, $attempt - 1)) + (Get-Random -Maximum 3)
        Write-LabLog "$Method $Path failed ($problem); retrying in $delay s."
        Start-Sleep -Seconds $delay
    }
}

function Get-LabRoleAssignment {
    # The principal's role assignments at, above and below the scope, read from Azure Resource
    # Manager without Microsoft Graph.
    param(
        [Parameter(Mandatory)][string]$Scope,
        [Parameter(Mandatory)][string]$PrincipalId
    )

    $filter = [uri]::EscapeDataString("principalId eq '$PrincipalId'")
    $path = "$Scope/providers/Microsoft.Authorization/roleAssignments?api-version=$authorizationApiVersion&`$filter=$filter"
    $assignments = [System.Collections.Generic.List[object]]::new()

    for ($page = 1; $path; $page++) {
        if ($page -gt 50) { throw "Listing the role assignments of $PrincipalId returned more than 50 pages." }
        $response = Invoke-LabArmRequest -Method GET -Path $path
        if ([int]$response.StatusCode -ne 200) {
            throw "Listing the role assignments of $PrincipalId at $Scope returned HTTP $([int]$response.StatusCode): $($response.Content)"
        }

        $body = $response.Content | ConvertFrom-Json
        $items = if ($body.PSObject.Properties['value']) { @($body.value) } else { @() }
        foreach ($item in $items) {
            # The filter already selects the principal; checking again keeps other principals safe.
            if ([string]$item.properties.principalId -ne $PrincipalId) { continue }
            $assignmentScope = ([string]$item.properties.scope).TrimEnd('/')
            $relation = 'Above'
            if ($assignmentScope -eq $Scope) { $relation = 'AtScope' }
            elseif ($assignmentScope.StartsWith("$Scope/", [StringComparison]::OrdinalIgnoreCase)) { $relation = 'Below' }
            $assignments.Add([pscustomobject]@{
                    Id       = [string]$item.id
                    RoleId   = ([string]$item.properties.roleDefinitionId).Split('/')[-1].ToLowerInvariant()
                    Scope    = $assignmentScope
                    Relation = $relation
                })
        }

        $path = $null
        if ($body.PSObject.Properties['nextLink'] -and $body.nextLink) {
            $path = ([uri][string]$body.nextLink).PathAndQuery
        }
    }
    return , $assignments.ToArray()
}

function Wait-LabRoleAssignment {
    # Reads the principal's assignments until $Until accepts them, for at most $maxConfirmAttempts reads.
    param(
        [Parameter(Mandatory)][string]$Scope,
        [Parameter(Mandatory)][string]$PrincipalId,
        [Parameter(Mandatory)][scriptblock]$Until,
        [Parameter(Mandatory)][string]$Failure
    )

    for ($attempt = 1; ; $attempt++) {
        $assignments = Get-LabRoleAssignment -Scope $Scope -PrincipalId $PrincipalId
        if (& $Until $assignments) { return , $assignments }
        if ($attempt -ge $maxConfirmAttempts) {
            throw "$Failure after $maxConfirmAttempts checks over $(($maxConfirmAttempts - 1) * $confirmDelaySeconds) s."
        }
        Start-Sleep -Seconds $confirmDelaySeconds
    }
}

$labScope = "Deployment type '{0}', subscription {1}, resource group '{2}', regions '{3}'." -f
    $DeploymentType, $SubscriptionId, $ResourceGroupName, ($PreferredLocation -join ', ')
Write-LabLog "$labScope Foundations deploys nothing; it makes participants Readers of their resource group."

# Validate the platform inputs here, before any Azure call: the param block stays exactly as the
# platform contract documents it.
if ($DeploymentType -ne 'resourcegroup') {
    throw ("Foundations supports only deploymentType 'resourcegroup', not '$DeploymentType': the other types make " +
        'participants Owners of the subscription. Set deploymentType to resourcegroup in lab-defaults.json.')
}
if (-not (Test-LabGuid $SubscriptionId)) { throw "SubscriptionId '$SubscriptionId' is not a subscription ID." }
if ([string]::IsNullOrWhiteSpace($ResourceGroupName)) {
    throw "DeploymentType 'resourcegroup' requires the participant's ResourceGroupName."
}
$participantIds = @(@(foreach ($value in $AllowedEntraUserIds) {
            ([string]$value) -split '[,;\s]+' | Where-Object { $_ }
        }) | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique)
if ($participantIds.Count -eq 0) { throw "AllowedEntraUserIds must contain the participant's Entra object ID." }
foreach ($participantId in $participantIds) {
    if (-not (Test-LabGuid $participantId)) { throw "AllowedEntraUserIds contains '$participantId', which is not an Entra object ID." }
}

try { $tenantId = [string](Get-AzContext).Tenant.Id } catch { $tenantId = '' }
if (-not (Test-LabGuid $tenantId)) {
    throw 'No Az context with a tenant ID. The platform signs in Az PowerShell before this script runs; for a local test, run Connect-AzAccount first.'
}
if (-not (Get-Command -Name Update-MhhToken -ErrorAction SilentlyContinue)) {
    throw 'Update-MhhToken is not available. Run this script on the MicroHack platform or in the adminpwsh image.'
}

$groupScope = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroupName"
$isElevatedHere = { param($assignment) $assignment.Relation -eq 'AtScope' -and $elevatedRoles.ContainsKey($assignment.RoleId) }
$isReaderHere = { param($assignment) $assignment.Relation -eq 'AtScope' -and $assignment.RoleId -eq $readerRoleId }

foreach ($participantId in $participantIds) {
    $assignments = Get-LabRoleAssignment -Scope $groupScope -PrincipalId $participantId

    foreach ($inherited in @($assignments | Where-Object { $_.Relation -eq 'Above' -and $elevatedRoles.ContainsKey($_.RoleId) })) {
        Write-Warning ("Participant $participantId inherits $($elevatedRoles[$inherited.RoleId]) from $($inherited.Scope). " +
            'This script changes only assignments made at the resource group; remove that one where it was made.')
    }

    # Assignments made at exactly the resource group, to this participant only. Inherited assignments
    # and other principals are left alone.
    foreach ($assignment in @($assignments | Where-Object { & $isElevatedHere $_ })) {
        $role = $elevatedRoles[$assignment.RoleId]
        $response = Invoke-LabArmRequest -Method DELETE -Path "$($assignment.Id)?api-version=$authorizationApiVersion"
        $status = [int]$response.StatusCode
        if ($status -notin 200, 204) {
            throw "Could not remove $role from participant $participantId at $groupScope (HTTP $status): $($response.Content)"
        }
        Write-LabLog "Removed $role from participant $participantId at $groupScope."
    }

    $assignments = Wait-LabRoleAssignment -Scope $groupScope -PrincipalId $participantId `
        -Failure "Participant $participantId still has an elevated role at $groupScope" `
        -Until { param($current) @($current | Where-Object { & $isElevatedHere $_ }).Count -eq 0 }

    if (@($assignments | Where-Object { & $isReaderHere $_ }).Count -gt 0) {
        Write-LabLog "Participant $participantId is Reader of $groupScope."
        continue
    }

    $payload = @{
        properties = @{
            roleDefinitionId = "/subscriptions/$SubscriptionId/providers/Microsoft.Authorization/roleDefinitions/$readerRoleId"
            principalId      = $participantId
            principalType    = 'User'
        }
    } | ConvertTo-Json -Depth 3 -Compress
    $path = "$groupScope/providers/Microsoft.Authorization/roleAssignments/$([guid]::NewGuid())?api-version=$authorizationApiVersion"
    $response = Invoke-LabArmRequest -Method PUT -Path $path -Payload $payload
    $status = [int]$response.StatusCode
    if ($status -notin 200, 201 -and -not ($status -eq 409 -and [string]$response.Content -match 'RoleAssignmentExists')) {
        throw "Could not make participant $participantId Reader of $groupScope (HTTP $status): $($response.Content)"
    }

    $null = Wait-LabRoleAssignment -Scope $groupScope -PrincipalId $participantId `
        -Failure "Participant $participantId is still not Reader of $groupScope" `
        -Until { param($current) @($current | Where-Object { & $isReaderHere $_ }).Count -gt 0 }
    Write-LabLog "Made participant $participantId Reader of $groupScope."
}
Write-LabLog "Lab tenant $tenantId."

# Dashboard entries, emitted only now that no participant is Owner of their resource group.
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
