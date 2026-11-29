<#
.SYNOPSIS
    Offline checks for Agentic Data Engineering Foundations. Installs nothing and calls no service.

.DESCRIPTION
    1. Every PowerShell script parses, and PSScriptAnalyzer reports no findings when it is installed.
       installCopilot.ps1 also uses only Windows PowerShell 5.1-compatible syntax and commands.
    2. deploy-lab.ps1 declares the platform's parameter block exactly, and lab-defaults.json has the
       agreed values. With -SchemaPath, lab-defaults.json is also validated against that schema file.
    3. deploy-lab.ps1 runs against mocks: exactly two dashboard entries, failure cases, no Azure calls.
    4. installCopilot.ps1 helpers run against fixtures and, on macOS or Linux, the whole installer runs
       against mocked winget and fake node, npm, copilot and pwsh commands.
    5. Relative Markdown links and anchors resolve, with exact case, in simulated participant and
       coach copies of the published content.

    Run it with PowerShell 7.4 or later, from any folder:
        pwsh ./labautomation/tests/Invoke-OfflineChecks.ps1 [-SchemaPath <lab-defaults-schema.json>]
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'Console test report.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
    Justification = 'Mocks of native commands set $global:LASTEXITCODE, as a real process does.')]
param(
    [string]$SchemaPath = '',
    [switch]$RequireScriptAnalyzer
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$installerPath = Join-Path $repoRoot 'installCopilot.ps1'
$hookPath = Join-Path (Join-Path $repoRoot 'labautomation') 'deploy-lab.ps1'
$defaultsPath = Join-Path (Join-Path $repoRoot 'labautomation') 'lab-defaults.json'

$results = @{ Pass = 0; Fail = 0; Skip = 0 }

function Write-Check {
    param([bool]$Condition, [string]$Name, [string]$Detail = '')
    if ($Condition) {
        $results.Pass++
        Write-Host "  PASS $Name" -ForegroundColor Green
    }
    else {
        $results.Fail++
        Write-Host "  FAIL $Name $Detail" -ForegroundColor Red
    }
}

function Write-Skip {
    param([string]$Name, [string]$Reason)
    $results.Skip++
    Write-Host "  SKIP $Name ($Reason)" -ForegroundColor Yellow
}

function Get-ScriptAst {
    param([string]$Path)
    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$parseErrors)
    return [pscustomobject]@{ Ast = $ast; Errors = @($parseErrors) }
}

function Write-FakeCommand {
    # A fake native command for macOS or Linux: a shell script that prints fixed text.
    param([string]$Path, [string]$Output = '')
    $directory = Split-Path -Parent $Path
    $null = New-Item -ItemType Directory -Force -Path $directory
    $escaped = $Output.Replace("'", "'\''")
    Set-Content -LiteralPath $Path -Value "#!/bin/sh`necho '$escaped'" -NoNewline
    [IO.File]::SetUnixFileMode($Path, [IO.UnixFileMode]'UserRead, UserWrite, UserExecute')
}

$scripts = @(Get-ChildItem -Path $repoRoot -Recurse -File -Filter *.ps1 |
        Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })

# ------------------------------------------------------------------
Write-Host "`n1. Parse and PSScriptAnalyzer" -ForegroundColor Cyan
foreach ($script in $scripts) {
    $parsed = Get-ScriptAst -Path $script.FullName
    Write-Check ($parsed.Errors.Count -eq 0) "parses: $($script.Name)" -Detail (($parsed.Errors | ForEach-Object { $_.ToString() }) -join '; ')
}

if (Get-Module -ListAvailable -Name PSScriptAnalyzer) {
    Import-Module PSScriptAnalyzer
    foreach ($script in $scripts) {
        $findings = @(Invoke-ScriptAnalyzer -Path $script.FullName)
        Write-Check ($findings.Count -eq 0) "PSScriptAnalyzer: $($script.Name)" -Detail (($findings | ForEach-Object { "$($_.RuleName) line $($_.Line)" }) -join '; ')
    }
    $compatibility = @{
        Rules = @{
            PSUseCompatibleSyntax   = @{ Enable = $true; TargetVersions = @('5.1', '7.0') }
            PSUseCompatibleCommands = @{
                Enable         = $true
                TargetProfiles = @('win-48_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework')
            }
        }
    }
    $findings = @(Invoke-ScriptAnalyzer -Path $installerPath -Settings $compatibility -IncludeRule PSUseCompatibleSyntax, PSUseCompatibleCommands)
    Write-Check ($findings.Count -eq 0) 'installCopilot.ps1 is Windows PowerShell 5.1 compatible' -Detail (($findings | ForEach-Object { "$($_.Message) line $($_.Line)" }) -join '; ')
}
elseif ($RequireScriptAnalyzer) {
    Write-Check $false 'PSScriptAnalyzer is installed' -Detail 'Install-Module PSScriptAnalyzer, then rerun.'
}
else {
    Write-Skip 'PSScriptAnalyzer' 'module not installed; this script installs nothing'
}

# ------------------------------------------------------------------
Write-Host "`n2. Platform contract" -ForegroundColor Cyan
$documentedParamBlock = @'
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
'@
$hookAst = (Get-ScriptAst -Path $hookPath).Ast
Write-Check ($null -ne $hookAst.ParamBlock -and
    ($hookAst.ParamBlock.Extent.Text -replace "`r`n", "`n") -ceq ($documentedParamBlock -replace "`r`n", "`n")) 'deploy-lab.ps1 param block is identical to the contract'
Write-Check ($null -ne $hookAst.ParamBlock -and $hookAst.ParamBlock.Attributes.Count -eq 0) 'deploy-lab.ps1 param block has no attributes'

$allowedHookCommands = @(
    'ConvertFrom-Json', 'ConvertTo-Json', 'ForEach-Object', 'Get-AzContext', 'Get-Command', 'Get-LabRoleAssignment',
    'Get-Random', 'Invoke-AzRestMethod', 'Invoke-LabArmRequest', 'Out-Null', 'Select-Object', 'Set-StrictMode',
    'Start-Sleep', 'Test-LabGuid', 'Update-MhhToken', 'Wait-LabRoleAssignment', 'Where-Object', 'Write-Host',
    'Write-LabLog', 'Write-Warning'
)
$hookCommands = @($hookAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
        ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
$unexpected = @($hookCommands | Where-Object { $_ -notin $allowedHookCommands })
Write-Check ($unexpected.Count -eq 0) 'deploy-lab.ps1 uses no deployment command: only the Az context, token refresh, the ARM REST API and logging' -Detail ($unexpected -join ', ')

$defaultsText = Get-Content -Raw -LiteralPath $defaultsPath
$defaults = $defaultsText | ConvertFrom-Json -AsHashtable
Write-Check ($defaults.deploymentType -ceq 'resourcegroup') 'deploymentType is resourcegroup'
Write-Check ((@($defaults.groups) -join ',') -ceq 'M365-E5-Users') 'groups is exactly ["M365-E5-Users"] (never GHCPUsers)'
Write-Check ($defaults.labsPerSubscription -eq 100) 'labsPerSubscription is 100'
Write-Check ($defaults.preferredLocation -ceq 'swedencentral') 'preferredLocation is swedencentral'
Write-Check ($defaults.estimatedDailyCostsUsd -eq 1) 'estimatedDailyCostsUsd is 1 (values below 1 default to 25)'
Write-Check ($defaults.estimatedSharedDeploymentDailyCostsUsd -eq 0) 'estimatedSharedDeploymentDailyCostsUsd is 0'
Write-Check ($defaults.Quality -ceq 'Testing') 'Quality is Testing'
$banners = $defaults.contentPreparation.banners
Write-Check ($banners.challenges.download -eq $false -and $banners.solutions.download -eq $false) 'download banners are off'
Write-Check ($banners.challenges.parentReadme -eq $true -and $banners.solutions.parentReadme -eq $true) 'parent Readme banners are on'
if ($SchemaPath) {
    $schemaErrors = $null
    $valid = Test-Json -Json $defaultsText -SchemaFile $SchemaPath -ErrorVariable schemaErrors -ErrorAction SilentlyContinue
    Write-Check $valid 'lab-defaults.json passes the platform schema' -Detail (($schemaErrors | ForEach-Object { "$_" }) -join '; ')
}
else {
    Write-Skip 'lab-defaults.json schema validation' 'pass -SchemaPath with a local copy of lab-defaults-schema.json'
}

# ------------------------------------------------------------------
Write-Host "`n3. deploy-lab.ps1 against mocks" -ForegroundColor Cyan
$labTenant = '72f988bf-0000-4000-8000-000000000001'
$labSubscription = 'b3c4d5e6-0000-4000-8000-000000000003'
$labGroup = 'rg-foundations-lab-01'
$labUser = 'a1b2c3d4-0000-4000-8000-000000000002'
$secondUser = 'a1b2c3d4-0000-4000-8000-000000000004'
$otherPrincipal = 'c5d6e7f8-0000-4000-8000-000000000005'
$platformPrincipal = 'd7e8f9a0-0000-4000-8000-000000000006'
$subscriptionScope = "/subscriptions/$labSubscription"
# ARM can return another casing than the hook builds, so the mock uses 'resourcegroups'.
$groupScope = "/subscriptions/$labSubscription/resourcegroups/$labGroup"
$roles = @{
    Owner                   = '8e3af657-a8ff-443c-a75c-2fe8c4bcb635'
    Contributor             = 'b24988ac-6180-42a0-ab88-20f7382dd24c'
    UserAccessAdministrator = '18d7d88d-d35e-4fb5-a5c3-7773c20a72d9'
    RbacAdministrator       = 'f58310d9-a9f6-439a-9e8d-f62e7b41a168'
    Reader                  = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'
    StorageBlobDataReader   = '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1'
}
$roleNames = @{}
foreach ($key in $roles.Keys) { $roleNames[$roles[$key]] = $key }

$arm = @{
    Context        = $null
    Assignments    = [System.Collections.Generic.List[object]]::new()
    Calls          = [System.Collections.Generic.List[string]]::new()
    Sleeps         = [System.Collections.Generic.List[int]]::new()
    Forbidden      = [System.Collections.Generic.List[string]]::new()
    TokenRefreshes = 0
    CallsAtRefresh = -1
    TokenFresh     = $false
    Unrefreshed    = 0
    ContextReads   = 0
    Throttle       = 0
    DeleteMode     = 'Remove'
    PutConflict    = $false
}

function ConvertTo-MockAssignment {
    param([string]$Principal, [string]$Role, [string]$Scope)
    $name = [guid]::NewGuid().ToString()
    # ARM returns role definition IDs both with and without the subscription prefix.
    $definition = "/providers/Microsoft.Authorization/roleDefinitions/$Role"
    if ($Scope -like '/subscriptions/*/*') { $definition = "/subscriptions/$labSubscription$definition" }
    return [pscustomobject]@{
        Id               = "$Scope/providers/Microsoft.Authorization/roleAssignments/$name"
        Name             = $name
        Principal        = $Principal
        RoleId           = $Role
        RoleDefinitionId = $definition
        Scope            = $Scope
    }
}

function Initialize-MockArm {
    param([object[]]$Assignments = @())
    $arm.Context = [pscustomobject]@{ Tenant = [pscustomobject]@{ Id = $labTenant } }
    $arm.Assignments.Clear()
    foreach ($assignment in $Assignments) { $arm.Assignments.Add($assignment) }
    $arm.Calls.Clear()
    $arm.Sleeps.Clear()
    $arm.TokenRefreshes = 0
    $arm.CallsAtRefresh = -1
    $arm.TokenFresh = $false
    $arm.Unrefreshed = 0
    $arm.ContextReads = 0
    $arm.Throttle = 0
    $arm.DeleteMode = 'Remove'
    $arm.PutConflict = $false
}

function ConvertTo-MockResponse {
    param([int]$StatusCode, [object]$Body = $null)
    $content = ''
    if ($null -ne $Body) { $content = $Body | ConvertTo-Json -Depth 6 -Compress }
    return [pscustomobject]@{ StatusCode = $StatusCode; Content = $content; Headers = $null }
}

function Get-MockRole {
    # The role names a principal holds at exactly the scope, sorted and comma-separated.
    param([string]$Principal, [string]$Scope)
    return (@($arm.Assignments | Where-Object { $_.Principal -eq $Principal -and $_.Scope -eq $Scope } |
                ForEach-Object { $roleNames[$_.RoleId] } | Sort-Object) -join ',')
}

function Get-MockCallCount {
    param([string]$Method)
    return @(@($arm.Calls) -like "$Method *").Count
}

function Test-OnlyGroupRoleCall {
    # Every Azure call reads or changes role assignments at the participant's resource group.
    $prefix = "$groupScope/providers/Microsoft.Authorization/roleAssignments"
    return (@($arm.Calls | Where-Object { ($_ -split ' ', 2)[1] -notlike "$prefix*" }).Count -eq 0)
}

Set-Item -Path function:Get-AzContext -Value { $arm.ContextReads++; $arm.Context }
Set-Item -Path function:Update-MhhToken -Value {
    $arm.TokenRefreshes++
    $arm.TokenFresh = $true
    if ($arm.CallsAtRefresh -lt 0) { $arm.CallsAtRefresh = $arm.Calls.Count }
}
Set-Item -Path function:Start-Sleep -Value { param([int]$Seconds) $arm.Sleeps.Add($Seconds) }
Set-Item -Path function:Invoke-AzRestMethod -Value {
    param([string]$Path, [string]$Method = 'GET', [string]$Payload = '')
    $arm.Calls.Add("$Method $Path")
    # The platform asks for a token refresh before each call in a retry or waiting loop.
    if (-not $arm.TokenFresh) { $arm.Unrefreshed++ }
    $arm.TokenFresh = $false
    if ($arm.Throttle -gt 0) {
        $arm.Throttle--
        return ConvertTo-MockResponse -StatusCode 429 -Body @{ error = @{ code = 'TooManyRequests' } }
    }
    $resource, $query = $Path -split '\?', 2
    switch ($Method) {
        'GET' {
            if ([uri]::UnescapeDataString([string]$query) -notmatch "principalId eq '([0-9a-fA-F-]{36})'") {
                return ConvertTo-MockResponse -StatusCode 400 -Body @{ error = @{ code = 'InvalidFilter' } }
            }
            $principal = $Matches[1]
            $items = @($arm.Assignments | Where-Object { $_.Principal -eq $principal } | ForEach-Object {
                    @{
                        id         = $_.Id
                        name       = $_.Name
                        type       = 'Microsoft.Authorization/roleAssignments'
                        properties = @{ roleDefinitionId = $_.RoleDefinitionId; principalId = $_.Principal; principalType = 'User'; scope = $_.Scope }
                    }
                })
            return ConvertTo-MockResponse -StatusCode 200 -Body @{ value = $items }
        }
        'DELETE' {
            $match = @($arm.Assignments | Where-Object { $_.Id -eq $resource })
            if ($match.Count -eq 0) { return ConvertTo-MockResponse -StatusCode 204 }
            if ($arm.DeleteMode -eq 'Forbidden') { return ConvertTo-MockResponse -StatusCode 403 -Body @{ error = @{ code = 'AuthorizationFailed' } } }
            if ($arm.DeleteMode -eq 'Remove') { [void]$arm.Assignments.Remove($match[0]) }
            return ConvertTo-MockResponse -StatusCode 200 -Body @{ id = $resource }
        }
        'PUT' {
            $properties = ($Payload | ConvertFrom-Json).properties
            $scope = ($resource -split '/providers/Microsoft.Authorization/roleAssignments/', 2)[0]
            $role = ([string]$properties.roleDefinitionId).Split('/')[-1]
            $assignment = ConvertTo-MockAssignment -Principal $properties.principalId -Role $role -Scope $scope
            $exists = @($arm.Assignments | Where-Object { $_.Principal -eq $assignment.Principal -and $_.RoleId -eq $role -and $_.Scope -eq $scope }).Count -gt 0
            if ($arm.PutConflict -or $exists) {
                # Someone else created the same assignment first.
                if (-not $exists) { $arm.Assignments.Add($assignment) }
                return ConvertTo-MockResponse -StatusCode 409 -Body @{ error = @{ code = 'RoleAssignmentExists' } }
            }
            $arm.Assignments.Add($assignment)
            return ConvertTo-MockResponse -StatusCode 201 -Body @{ id = $assignment.Id }
        }
    }
    return ConvertTo-MockResponse -StatusCode 405
}
foreach ($name in @('Connect-AzAccount', 'Set-AzContext', 'New-AzResourceGroup', 'New-AzResourceGroupDeployment',
        'New-AzResource', 'Get-AzAccessToken', 'Get-AzRoleAssignment', 'New-AzRoleAssignment', 'Remove-AzRoleAssignment',
        'Get-MhhLabUser', 'Invoke-MhhDeploymentWithRegionFallback', 'az', 'fab')) {
    Set-Item -Path "function:$name" -Value ([scriptblock]::Create("`$arm.Forbidden.Add('$name')"))
}

function Invoke-Hook {
    param([hashtable]$Parameters)
    $emitted = [System.Collections.Generic.List[object]]::new()
    $warnings = [System.Collections.Generic.List[string]]::new()
    $failure = $null
    try {
        & $hookPath @Parameters 6>$null 3>&1 | ForEach-Object {
            if ($_ -is [System.Management.Automation.WarningRecord]) { $warnings.Add($_.Message) }
            else { $emitted.Add($_) }
        }
    }
    catch {
        $failure = $_.Exception.Message
    }
    return [pscustomobject]@{ Emitted = @($emitted); Warnings = @($warnings); Failure = $failure }
}

function Test-DashboardEntry {
    param([object[]]$Emitted, [string]$Tenant)
    if ($Emitted.Count -ne 2) { return $false }
    foreach ($item in $Emitted) {
        if ($item -isnot [hashtable] -or @($item.Keys).Count -ne 1 -or -not $item.ContainsKey('HackboxCredential')) { return $false }
        $credential = $item.HackboxCredential
        if ($credential -isnot [hashtable] -or -not $credential.name -or -not $credential.value -or -not $credential.note) { return $false }
    }
    return ($Emitted[0].HackboxCredential.name -ceq 'Lab tenant ID' -and
        $Emitted[0].HackboxCredential.value -ceq $Tenant -and
        $Emitted[1].HackboxCredential.name -ceq 'Fabric portal' -and
        $Emitted[1].HackboxCredential.value -ceq 'https://app.fabric.microsoft.com')
}

$baseParameters = @{
    DeploymentType      = 'resourcegroup'
    SubscriptionId      = $labSubscription
    ResourceGroupName   = $labGroup
    PreferredLocation   = @('swedencentral')
    AllowedEntraUserIds = @($labUser)
}

# The platform's starting point: the participant is Owner of the group and Reader of the subscription.
Initialize-MockArm -Assignments @(
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope),
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Reader -Scope $subscriptionScope),
    (ConvertTo-MockAssignment -Principal $otherPrincipal -Role $roles.Owner -Scope $groupScope),
    (ConvertTo-MockAssignment -Principal $platformPrincipal -Role $roles.Owner -Scope $subscriptionScope)
)
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant)) 'platform start: emits exactly Lab tenant ID and Fabric portal, in order' -Detail "$($run.Failure)"
Write-Check ((Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader') 'platform start: the participant is Reader, not Owner, of the resource group' -Detail (Get-MockRole -Principal $labUser -Scope $groupScope)
Write-Check ((Get-MockRole -Principal $labUser -Scope $subscriptionScope) -ceq 'Reader' -and
    (Get-MockRole -Principal $otherPrincipal -Scope $groupScope) -ceq 'Owner' -and
    (Get-MockRole -Principal $platformPrincipal -Scope $subscriptionScope) -ceq 'Owner') 'platform start: inherited assignments and other principals are left alone'
Write-Check ($arm.CallsAtRefresh -eq 0 -and $arm.Unrefreshed -eq 0) 'platform start: Update-MhhToken runs before every Azure call' -Detail "refreshes: $($arm.TokenRefreshes), calls without one: $($arm.Unrefreshed)"
Write-Check ((Test-OnlyGroupRoleCall) -and (Get-MockCallCount -Method DELETE) -eq 1 -and (Get-MockCallCount -Method PUT) -eq 1) 'platform start: every Azure call is a role-assignment call at the resource group' -Detail ($arm.Calls -join '; ')
Write-Check ($run.Warnings.Count -eq 0) 'platform start: no warnings' -Detail ($run.Warnings -join '; ')

Initialize-MockArm -Assignments @(foreach ($role in 'Owner', 'Contributor', 'UserAccessAdministrator', 'RbacAdministrator', 'StorageBlobDataReader') {
        ConvertTo-MockAssignment -Principal $labUser -Role $roles[$role] -Scope $groupScope
    })
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader,StorageBlobDataReader' -and
    (Get-MockCallCount -Method DELETE) -eq 4) 'elevated roles: removes Owner, Contributor, User Access Administrator and RBAC Administrator, nothing else' -Detail "$($run.Failure) $(Get-MockRole -Principal $labUser -Scope $groupScope)"

Initialize-MockArm -Assignments @(
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $subscriptionScope),
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope)
)
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Get-MockRole -Principal $labUser -Scope $subscriptionScope) -ceq 'Owner' -and
    (Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader' -and $run.Warnings.Count -eq 1 -and
    $run.Warnings[0] -match 'inherits Owner') 'inherited Owner: left alone with a warning; the group assignment is still removed' -Detail ($run.Warnings -join '; ')

Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Reader -Scope $groupScope))
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant) -and
    @($arm.Calls | Where-Object { $_ -notlike 'GET *' }).Count -eq 0) 'rerun: only reads, changes nothing and emits both entries' -Detail ($arm.Calls -join '; ')

Initialize-MockArm -Assignments @(
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Reader -Scope $groupScope),
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope)
)
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader' -and
    (Get-MockCallCount -Method DELETE) -eq 1 -and (Get-MockCallCount -Method PUT) -eq 0) 'Owner granted again by the platform: removed again, Reader kept'

Initialize-MockArm -Assignments @(
    (ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope),
    (ConvertTo-MockAssignment -Principal $secondUser -Role $roles.Owner -Scope $groupScope)
)
$parameters = $baseParameters.Clone()
$parameters.AllowedEntraUserIds = @("$labUser, $($secondUser.ToUpperInvariant())")
$run = Invoke-Hook -Parameters $parameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant) -and
    (Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader' -and
    (Get-MockRole -Principal $secondUser -Scope $groupScope) -ceq 'Reader') 'two participants in one value: both become Readers' -Detail "$($run.Failure)"

Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope))
$arm.Throttle = 2
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader' -and $arm.Sleeps.Count -eq 2 -and
    ($arm.Sleeps | Measure-Object -Maximum).Maximum -le 62 -and $arm.Unrefreshed -eq 0) 'throttled (HTTP 429): retries with bounded backoff and a fresh token, then succeeds' -Detail "$($run.Failure) sleeps: $($arm.Sleeps -join ','), calls without a refresh: $($arm.Unrefreshed)"

Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope))
$arm.DeleteMode = 'Ignore'
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($run.Failure -match 'still has an elevated role' -and $run.Emitted.Count -eq 0 -and (Get-MockCallCount -Method PUT) -eq 0 -and
    $arm.Sleeps.Count -eq 11 -and @($arm.Sleeps | Where-Object { $_ -ne 5 }).Count -eq 0 -and $arm.Unrefreshed -eq 0) 'Owner still assigned after the delete: fails after a bounded wait with a fresh token per check, before emitting anything' -Detail "$($run.Failure) sleeps: $($arm.Sleeps.Count), calls without a refresh: $($arm.Unrefreshed)"

Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope))
$arm.DeleteMode = 'Forbidden'
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($run.Failure -match 'Could not remove Owner .*HTTP 403' -and $run.Emitted.Count -eq 0) 'Owner removal refused (HTTP 403): fails before emitting anything' -Detail "$($run.Failure)"

Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope))
$arm.PutConflict = $true
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant) -and
    (Get-MockRole -Principal $labUser -Scope $groupScope) -ceq 'Reader') 'Reader created concurrently (HTTP 409 RoleAssignmentExists): treated as done' -Detail "$($run.Failure)"

foreach ($type in 'subscription', 'resourcegroup-with-subscriptionowner') {
    Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope))
    $parameters = $baseParameters.Clone()
    $parameters.DeploymentType = $type
    $run = Invoke-Hook -Parameters $parameters
    Write-Check ($run.Failure -match "supports only deploymentType 'resourcegroup'" -and $run.Emitted.Count -eq 0 -and $arm.Calls.Count -eq 0 -and
        $arm.TokenRefreshes -eq 0 -and $arm.ContextReads -eq 0) "${type}: refused before any Azure call" -Detail "$($run.Failure)"
}

$inputCases = @(
    @{ Name = 'no participant IDs'; Key = 'AllowedEntraUserIds'; Value = @(); Pattern = 'must contain' },
    @{ Name = 'malformed participant ID'; Key = 'AllowedEntraUserIds'; Value = @('not-a-guid'); Pattern = 'not an Entra object ID' },
    @{ Name = 'no resource group name'; Key = 'ResourceGroupName'; Value = ''; Pattern = 'requires the participant' },
    @{ Name = 'malformed subscription ID'; Key = 'SubscriptionId'; Value = 'not-a-guid'; Pattern = 'is not a subscription ID' }
)
foreach ($case in $inputCases) {
    Initialize-MockArm
    $parameters = $baseParameters.Clone()
    $parameters[$case.Key] = $case.Value
    $run = Invoke-Hook -Parameters $parameters
    Write-Check ($run.Failure -match $case.Pattern -and $run.Emitted.Count -eq 0 -and $arm.Calls.Count -eq 0 -and $arm.TokenRefreshes -eq 0) "$($case.Name): fails before any Azure call" -Detail "$($run.Failure)"
}

$contextCases = @(
    @{ Name = 'no Az context'; Context = $null },
    @{ Name = 'malformed tenant ID'; Context = [pscustomobject]@{ Tenant = [pscustomobject]@{ Id = 'not-a-tenant-id' } } }
)
foreach ($case in $contextCases) {
    Initialize-MockArm -Assignments @((ConvertTo-MockAssignment -Principal $labUser -Role $roles.Owner -Scope $groupScope))
    $arm.Context = $case.Context
    $run = Invoke-Hook -Parameters $baseParameters
    Write-Check ($run.Failure -match 'No Az context' -and $run.Emitted.Count -eq 0 -and $arm.Calls.Count -eq 0) "$($case.Name): fails before any Azure call" -Detail "$($run.Failure)"
}

Write-Check ($arm.Forbidden.Count -eq 0) 'no deployment, Microsoft Graph or Fabric call in any run' -Detail ($arm.Forbidden -join ', ')
Remove-Item -Path function:Start-Sleep

# ------------------------------------------------------------------
Write-Host "`n4. installCopilot.ps1" -ForegroundColor Cyan
$installerAst = (Get-ScriptAst -Path $installerPath).Ast
foreach ($function in $installerAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    . ([scriptblock]::Create($function.Extent.Text))
}

$nodeVersions = @(
    @{ Text = 'v24.11.0'; Major = 24 }, @{ Text = 'v26.13.1'; Major = 26 }, @{ Text = 'v8.17.0'; Major = 8 },
    @{ Text = '24.22.3'; Major = 24 }, @{ Text = 'not node'; Major = $null }, @{ Text = ''; Major = $null }
)
foreach ($case in $nodeVersions) {
    $major = Get-NodeMajorVersion -VersionText $case.Text
    Write-Check ($major -eq $case.Major -and ($null -eq $major) -eq ($null -eq $case.Major)) "Get-NodeMajorVersion '$($case.Text)' -> $($case.Major)" -Detail "got $major"
}

$nodeActions = @(
    @{ Major = $null; Action = 'Install' }, @{ Major = 8; Action = 'Install' }, @{ Major = 22; Action = 'Install' },
    @{ Major = 24; Action = 'Upgrade' }, @{ Major = 26; Action = 'KeepNewer' }
)
foreach ($case in $nodeActions) {
    $action = Get-NodeAction -Major $case.Major -StandardMajor 24
    Write-Check ($action -ceq $case.Action) "Get-NodeAction $($case.Major) -> $($case.Action)" -Detail "got $action"
}

$wingetCases = @(
    @{ Hex = '00000000'; Action = 'install'; Outcome = 'Succeeded' },
    @{ Hex = '8A15002B'; Action = 'upgrade'; Outcome = 'NoChange' },
    @{ Hex = '8A15002B'; Action = 'install'; Outcome = 'NoChange' },
    @{ Hex = '8A150061'; Action = 'install'; Outcome = 'NoChange' },
    @{ Hex = '8A150109'; Action = 'install'; Outcome = 'RestartRequired' },
    @{ Hex = '8A150014'; Action = 'upgrade'; Outcome = 'NoChange' },
    @{ Hex = '8A150014'; Action = 'install'; Outcome = 'Failed' },
    @{ Hex = '8A150050'; Action = 'upgrade'; Outcome = 'NoChange' },
    @{ Hex = '8A150050'; Action = 'install'; Outcome = 'Failed' },
    @{ Hex = '8A15010E'; Action = 'install'; Outcome = 'Failed' },
    @{ Hex = '00000001'; Action = 'upgrade'; Outcome = 'Failed' }
)
foreach ($case in $wingetCases) {
    $outcome = Get-WinGetOutcome -ExitCode ([Convert]::ToInt32($case.Hex, 16)) -Action $case.Action
    Write-Check ($outcome -ceq $case.Outcome) "Get-WinGetOutcome 0x$($case.Hex) $($case.Action) -> $($case.Outcome)" -Detail "got $outcome"
}

$separator = [IO.Path]::PathSeparator
$merged = Get-RefreshedPath -MachinePath "A${separator}B" -UserPath "C${separator}A" -SessionPath "D${separator}${separator}B"
Write-Check ($merged -ceq "A${separator}B${separator}C${separator}D") 'Get-RefreshedPath merges saved and session PATH without duplicates' -Detail "got $merged"
$merged = Get-RefreshedPath -MachinePath '' -UserPath '' -SessionPath "D${separator}E"
Write-Check ($merged -ceq "D${separator}E") 'Get-RefreshedPath keeps the session PATH when no saved PATH exists' -Detail "got $merged"

if ($IsWindows) {
    Write-Skip 'Find-CopilotPath, Find-PwshPath and whole installer runs' 'the fakes are shell scripts; run on macOS or Linux'
}
else {
    $savedEnvironment = @{ Path = $env:PATH; LocalAppData = $env:LOCALAPPDATA; ProgramFiles = $env:ProgramFiles }
    $fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('foundations-checks-' + [guid]::NewGuid().ToString('N'))
    try {
        $bin = Join-Path $fixtureRoot 'bin'
        $env:LOCALAPPDATA = Join-Path $fixtureRoot 'LocalAppData'
        $env:ProgramFiles = Join-Path $fixtureRoot 'ProgramFiles'
        $env:PATH = $bin
        $msiCopilot = Join-Path (Join-Path $env:LOCALAPPDATA 'GitHubCopilotCLI') 'copilot.exe'
        $pathCopilot = Join-Path $bin 'copilot'

        Write-Check ($null -eq (Find-CopilotPath)) 'Find-CopilotPath: nothing installed -> none'
        Write-FakeCommand -Path $pathCopilot -Output '1.0.116'
        Write-Check ((Find-CopilotPath) -ceq $pathCopilot) 'Find-CopilotPath: npm or portable copilot on PATH is found'
        Write-FakeCommand -Path $msiCopilot -Output '1.0.116'
        Write-Check ((Find-CopilotPath) -ceq $msiCopilot) 'Find-CopilotPath: the winget MSI location comes first'

        Write-Check ($null -eq (Find-PwshPath)) 'Find-PwshPath: nothing installed -> none'
        $defaultPwsh = Join-Path (Join-Path (Join-Path $env:ProgramFiles 'PowerShell') '7') 'pwsh.exe'
        Write-FakeCommand -Path $defaultPwsh
        Write-Check ((Find-PwshPath) -ceq $defaultPwsh) 'Find-PwshPath: the default install location is found'
        Write-FakeCommand -Path (Join-Path $bin 'pwsh')
        Write-Check ((Find-PwshPath) -ceq (Join-Path $bin 'pwsh')) 'Find-PwshPath: pwsh on PATH comes first'
    }
    finally {
        $env:PATH = $savedEnvironment.Path
        $env:LOCALAPPDATA = $savedEnvironment.LocalAppData
        $env:ProgramFiles = $savedEnvironment.ProgramFiles
        Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    # Whole runs. winget and Start-Process are mocks; node, npm, copilot and pwsh are fake commands.
    # They run a copy of the installer whose saved Machine and User PATH reads come from variables
    # that the winget mock updates, as a real install updates the saved PATH.
    $seams = [ordered]@{
        '[Environment]::GetEnvironmentVariable("Path", "Machine")' = '$env:MOCK_SAVED_MACHINE_PATH'
        '[Environment]::GetEnvironmentVariable("Path", "User")'    = '$env:MOCK_SAVED_USER_PATH'
    }
    $seamedSource = Get-Content -Raw -LiteralPath $installerPath
    $seamsFound = $true
    foreach ($seam in $seams.Keys) {
        if ([regex]::Matches($seamedSource, [regex]::Escape($seam)).Count -ne 1) { $seamsFound = $false }
        $seamedSource = $seamedSource.Replace($seam, $seams[$seam])
    }
    Write-Check $seamsFound 'whole runs: the installer reads the saved Machine and User PATH once each'
    $seamedRoot = Join-Path ([IO.Path]::GetTempPath()) ('foundations-seamed-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Force -Path $seamedRoot
    $seamedInstaller = Join-Path $seamedRoot 'installCopilot.ps1'
    Set-Content -LiteralPath $seamedInstaller -Value $seamedSource -NoNewline

    $installerState = @{
        ExitCodes      = @{}
        WinGetCalls    = [System.Collections.Generic.List[string]]::new()
        AllWinGetCalls = [System.Collections.Generic.List[string]]::new()
        Started        = [System.Collections.Generic.List[object]]::new()
        ProgramFiles   = ''
        LocalAppData   = ''
    }
    function Add-MockSavedPath {
        param([string]$Directory)
        $env:MOCK_SAVED_MACHINE_PATH = (@($env:MOCK_SAVED_MACHINE_PATH, $Directory) | Where-Object { $_ }) -join [IO.Path]::PathSeparator
    }
    Set-Item -Path function:winget.exe -Value {
        $action = [string]$args[0]
        $id = [string]$args[[array]::IndexOf($args, '--id') + 1]
        $installerState.WinGetCalls.Add("$action $id")
        $installerState.AllWinGetCalls.Add("$action $id")
        $code = 0
        if ($installerState.ExitCodes.ContainsKey("$action $id")) { $code = $installerState.ExitCodes["$action $id"] }
        if ($code -eq 0 -and $action -eq 'install') {
            switch ($id) {
                'OpenJS.NodeJS.24' {
                    $nodeDirectory = Join-Path $installerState.ProgramFiles 'nodejs'
                    Write-FakeCommand -Path (Join-Path $nodeDirectory 'node.exe') -Output 'v24.22.3'
                    Write-FakeCommand -Path (Join-Path $nodeDirectory 'npm.cmd') -Output '11.6.2'
                    Add-MockSavedPath -Directory $nodeDirectory
                }
                'GitHub.Copilot' {
                    Write-FakeCommand -Path (Join-Path (Join-Path $installerState.LocalAppData 'GitHubCopilotCLI') 'copilot.exe') -Output '1.0.116'
                }
                'Microsoft.PowerShell' {
                    $pwshDirectory = Join-Path (Join-Path $installerState.ProgramFiles 'PowerShell') '7'
                    Write-FakeCommand -Path (Join-Path $pwshDirectory 'pwsh.exe')
                    Add-MockSavedPath -Directory $pwshDirectory
                }
            }
        }
        $global:LASTEXITCODE = $code
    }
    Set-Item -Path function:Start-Process -Value {
        param($FilePath, $WorkingDirectory, $ArgumentList)
        $installerState.Started.Add([pscustomobject]@{
                FilePath         = $FilePath
                WorkingDirectory = $WorkingDirectory
                ArgumentList     = @($ArgumentList)
                Path             = $env:PATH
            })
    }

    function Invoke-InstallerScenario {
        param([string]$NodeVersion = '', [switch]$CopilotOnPath, [switch]$NoPwsh, [hashtable]$ExitCodes = @{})

        $root = Join-Path ([IO.Path]::GetTempPath()) ('foundations-installer-' + [guid]::NewGuid().ToString('N'))
        $scenarioBin = Join-Path $root 'bin'
        $null = New-Item -ItemType Directory -Force -Path $scenarioBin
        if (-not $NoPwsh) { Write-FakeCommand -Path (Join-Path $scenarioBin 'pwsh') }
        if ($NodeVersion) {
            Write-FakeCommand -Path (Join-Path $scenarioBin 'node') -Output $NodeVersion
            Write-FakeCommand -Path (Join-Path $scenarioBin 'npm') -Output '10.9.2'
        }
        if ($CopilotOnPath) { Write-FakeCommand -Path (Join-Path $scenarioBin 'copilot') -Output '1.0.116' }

        $installerState.ExitCodes = $ExitCodes
        $installerState.WinGetCalls.Clear()
        $installerState.Started.Clear()
        $installerState.ProgramFiles = Join-Path $root 'ProgramFiles'
        $installerState.LocalAppData = Join-Path $root 'LocalAppData'

        $saved = @{ Path = $env:PATH; LocalAppData = $env:LOCALAPPDATA; ProgramFiles = $env:ProgramFiles }
        $env:PATH = $scenarioBin
        $env:LOCALAPPDATA = $installerState.LocalAppData
        $env:ProgramFiles = $installerState.ProgramFiles
        $env:MOCK_SAVED_MACHINE_PATH = ''
        $env:MOCK_SAVED_USER_PATH = ''
        try {
            $global:LASTEXITCODE = 0
            $output = (& $seamedInstaller *>&1 | ForEach-Object { "$_" }) -join "`n"
            $exitCode = $LASTEXITCODE
        }
        finally {
            $env:PATH = $saved.Path
            $env:LOCALAPPDATA = $saved.LocalAppData
            $env:ProgramFiles = $saved.ProgramFiles
            $env:MOCK_SAVED_MACHINE_PATH = ''
            $env:MOCK_SAVED_USER_PATH = ''
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
        return [pscustomobject]@{
            Output      = $output
            ExitCode    = $exitCode
            WinGetCalls = @($installerState.WinGetCalls)
            Started     = @($installerState.Started)
            Root        = $root
        }
    }

    function Test-Completed {
        param($Run, [string]$CopilotPath)
        return ($Run.Output -match 'SETUP COMPLETE' -and $Run.Started.Count -eq 1 -and
            $Run.Started[0].ArgumentList -contains '-NoExit' -and
            ($Run.Started[0].ArgumentList -join ' ') -like "*'$CopilotPath'*")
    }

    $run = Invoke-InstallerScenario
    $calls = $run.WinGetCalls -join ', '
    Write-Check ($calls -ceq 'install OpenJS.NodeJS.24, install GitHub.Copilot') 'fresh machine: installs Node.js 24 and Copilot CLI, nothing else' -Detail $calls
    Write-Check (Test-Completed -Run $run -CopilotPath (Join-Path (Join-Path (Join-Path $run.Root 'LocalAppData') 'GitHubCopilotCLI') 'copilot.exe')) 'fresh machine: completes and opens Copilot from the MSI location'
    Write-Check ($run.Output -match 'Node\.js version: v24\.22\.3' -and $run.Output -match 'npm version: 11\.6\.2') 'fresh machine: verifies the installed Node.js and npm'
    $startedPath = @()
    if ($run.Started.Count -eq 1) { $startedPath = @($run.Started[0].Path -split [regex]::Escape([IO.Path]::PathSeparator)) }
    Write-Check ($startedPath -contains (Join-Path (Join-Path $run.Root 'ProgramFiles') 'nodejs') -and $startedPath -contains (Join-Path $run.Root 'bin')) 'fresh machine: Copilot opens with the refreshed PATH, which has the new Node.js' -Detail ($startedPath -join ' ')

    $run = Invoke-InstallerScenario -NodeVersion 'v24.11.0' -CopilotOnPath -ExitCodes @{ 'upgrade GitHub.Copilot' = [Convert]::ToInt32('8A150014', 16) }
    $calls = $run.WinGetCalls -join ', '
    Write-Check ($calls -ceq 'upgrade OpenJS.NodeJS.24, upgrade GitHub.Copilot') 'Node.js 24 + npm Copilot: only update checks, on OpenJS.NodeJS.24' -Detail $calls
    Write-Check (Test-Completed -Run $run -CopilotPath (Join-Path (Join-Path $run.Root 'bin') 'copilot')) 'Node.js 24 + npm Copilot: opens the copilot found on PATH'
    Write-Check ($run.Output -match 'npm install -g @github/copilot') 'Node.js 24 + npm Copilot: explains how to update a non-winget Copilot'

    $run = Invoke-InstallerScenario -NodeVersion 'v24.11.0' -CopilotOnPath -ExitCodes @{ 'upgrade OpenJS.NodeJS.24' = [Convert]::ToInt32('8A15002B', 16) }
    Write-Check ((Test-Completed -Run $run -CopilotPath (Join-Path (Join-Path $run.Root 'bin') 'copilot')) -and $run.Output -notmatch 'WARNING|ERROR') 'Node.js 24 already current: no update is not a failure'

    $run = Invoke-InstallerScenario -NodeVersion 'v26.13.1' -CopilotOnPath
    $calls = $run.WinGetCalls -join ', '
    Write-Check ($calls -ceq 'upgrade GitHub.Copilot') 'Node.js 26: never installs or upgrades Node.js' -Detail $calls
    Write-Check ($run.Output -match 'does not downgrade' -and $run.Output -match 'SETUP COMPLETE') 'Node.js 26: warns and completes'

    $run = Invoke-InstallerScenario -NodeVersion 'v22.12.0' -CopilotOnPath
    $calls = $run.WinGetCalls -join ', '
    Write-Check ($calls -ceq 'install OpenJS.NodeJS.24, upgrade GitHub.Copilot') 'Node.js 22: installs Node.js 24' -Detail $calls

    $run = Invoke-InstallerScenario -ExitCodes @{ 'install OpenJS.NodeJS.24' = 1 }
    $calls = $run.WinGetCalls -join ', '
    Write-Check ($run.ExitCode -eq 1 -and $run.Output -match 'ERROR: winget install for Node\.js 24 LTS failed \(0x00000001\)') 'Node.js install fails: stops with an error and exit code 1' -Detail "exit $($run.ExitCode)"
    Write-Check ($run.Output -notmatch 'installation completed|SETUP COMPLETE' -and $run.Started.Count -eq 0 -and $calls -ceq 'install OpenJS.NodeJS.24') 'Node.js install fails: reports no success, installs nothing more, opens nothing' -Detail $calls

    $run = Invoke-InstallerScenario -NodeVersion 'v24.11.0' -ExitCodes @{ 'install GitHub.Copilot' = 1 }
    Write-Check ($run.ExitCode -eq 1 -and $run.Output -match 'ERROR: winget install for GitHub Copilot CLI failed' -and $run.Started.Count -eq 0) 'Copilot install fails: stops with an error'

    $run = Invoke-InstallerScenario -NodeVersion 'v24.11.0' -CopilotOnPath -ExitCodes @{ 'upgrade GitHub.Copilot' = 1; 'upgrade OpenJS.NodeJS.24' = 1 }
    Write-Check ($run.Output -match 'WARNING: winget upgrade for GitHub Copilot CLI failed' -and $run.Output -match 'SETUP COMPLETE') 'failed update checks: warn and continue'

    $run = Invoke-InstallerScenario -NoPwsh -NodeVersion 'v24.11.0' -CopilotOnPath
    $calls = $run.WinGetCalls -join ', '
    $installedPwsh = Join-Path (Join-Path (Join-Path (Join-Path $run.Root 'ProgramFiles') 'PowerShell') '7') 'pwsh.exe'
    Write-Check ($calls -like 'install Microsoft.PowerShell,*' -and $run.Started.Count -eq 1 -and $run.Started[0].FilePath -ceq $installedPwsh) 'PowerShell 7 missing: installs it and finds it in the same session' -Detail $calls

    Write-Check (-not ($installerState.AllWinGetCalls -like '*OpenJS.NodeJS.LTS*') -and -not ($installerState.AllWinGetCalls -contains 'upgrade Microsoft.PowerShell')) 'no run uses OpenJS.NodeJS.LTS or updates PowerShell 7 from inside PowerShell 7' -Detail ($installerState.AllWinGetCalls -join ', ')

    Remove-Item -Path function:winget.exe, function:Start-Process
    Remove-Item -LiteralPath $seamedRoot -Recurse -Force -ErrorAction SilentlyContinue
}

# ------------------------------------------------------------------
Write-Host "`n5. Links in published copies" -ForegroundColor Cyan

function Get-HeadingAnchor {
    # GitHub-style heading anchors of a Markdown file.
    param([string]$Path)
    $anchors = [System.Collections.Generic.HashSet[string]]::new()
    $inFence = $false
    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence -or $line -notmatch '^#{1,6}\s+(.+?)\s*#*\s*$') { continue }
        $text = $Matches[1] -replace '\[([^\]]*)\]\([^)]*\)', '$1'
        $slug = ($text.ToLowerInvariant() -replace '[^\p{L}\p{Nd}\p{M}\s_-]', '') -replace '\s', '-'
        $candidate = $slug
        $suffix = 1
        while (-not $anchors.Add($candidate)) { $candidate = "$slug-$suffix"; $suffix++ }
    }
    return , $anchors
}

function Get-MarkdownLink {
    param([string]$Path)
    $inFence = $false
    $lineNumber = 0
    foreach ($line in Get-Content -LiteralPath $Path) {
        $lineNumber++
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        $text = $line -replace '`[^`]*`', ''
        foreach ($match in [regex]::Matches($text, '\]\(\s*(<[^>]*>|[^)\s]+)')) {
            [pscustomobject]@{ Line = $lineNumber; Target = $match.Groups[1].Value.Trim('<', '>') }
        }
    }
}

function Test-ExactPath {
    # Case-sensitive existence check below $Root, as on the Linux hosts that publish the content.
    param([string]$Root, [string]$RelativePath)
    $current = $Root
    foreach ($segment in ($RelativePath -split '/')) {
        $entry = Get-ChildItem -LiteralPath $current -Force | Where-Object { $_.Name -ceq $segment }
        if (-not $entry) { return $false }
        $current = $entry.FullName
    }
    return $true
}

$markdownFiles = @(Get-ChildItem -Path $repoRoot -Recurse -File -Filter *.md |
        Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' } |
        ForEach-Object { [IO.Path]::GetRelativePath($repoRoot, $_.FullName).Replace('\', '/') })
$copies = [ordered]@{
    participant = @('walkthrough', 'labautomation')
    coach       = @('challenges', 'labautomation')
}
foreach ($copy in $copies.Keys) {
    $removed = $copies[$copy]
    $broken = [System.Collections.Generic.List[string]]::new()
    $checked = 0
    foreach ($file in $markdownFiles | Where-Object { ($_ -split '/')[0] -notin $removed }) {
        foreach ($link in Get-MarkdownLink -Path (Join-Path $repoRoot $file)) {
            if ($link.Target -match '^[a-z][a-z0-9+.-]*:') { continue }
            $checked++
            $targetPath, $anchor = $link.Target -split '#', 2
            $targetPath = [uri]::UnescapeDataString($targetPath)
            $segments = [System.Collections.Generic.List[string]]::new()
            if ($targetPath) {
                $base = @(($file -split '/') | Select-Object -SkipLast 1)
                foreach ($segment in @($base + ($targetPath -split '/'))) {
                    if ($segment -eq '' -or $segment -eq '.') { continue }
                    if ($segment -eq '..') {
                        if ($segments.Count -eq 0) { $segments.Add('..'); break }
                        $segments.RemoveAt($segments.Count - 1)
                        continue
                    }
                    $segments.Add($segment)
                }
                $resolved = $segments -join '/'
            }
            else {
                $resolved = $file
            }
            $where = "${file}:$($link.Line) -> $($link.Target)"
            if ($segments -contains '..') { $broken.Add("$where (outside the content)"); continue }
            if (($resolved -split '/')[0] -in $removed) {
                # The landing page links to both sides; the platform publishes each side separately.
                if ($file -ceq 'Readme.md') { continue }
                $broken.Add("$where (not published in the $copy copy)")
                continue
            }
            if (-not (Test-ExactPath -Root $repoRoot -RelativePath $resolved)) { $broken.Add("$where (missing, or wrong case)"); continue }
            if ($anchor -and $resolved -like '*.md' -and -not (Get-HeadingAnchor -Path (Join-Path $repoRoot $resolved)).Contains($anchor)) {
                $broken.Add("$where (no such heading)")
            }
        }
    }
    Write-Check ($broken.Count -eq 0) "$copy copy: $checked relative links resolve with exact case" -Detail ($broken -join '; ')
}

# ------------------------------------------------------------------
Write-Host ''
$colour = if ($results.Fail -eq 0) { 'Green' } else { 'Red' }
Write-Host "Passed $($results.Pass), failed $($results.Fail), skipped $($results.Skip)." -ForegroundColor $colour
exit ([int]($results.Fail -gt 0))
