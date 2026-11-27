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

$allowedHookCommands = @('Get-AzContext', 'Set-StrictMode', 'Test-LabGuid', 'Where-Object', 'Write-Host', 'Write-LabLog', 'Write-Warning')
$hookCommands = @($hookAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
        ForEach-Object { $_.GetCommandName() } | Sort-Object -Unique)
$unexpected = @($hookCommands | Where-Object { $_ -notin $allowedHookCommands })
Write-Check ($unexpected.Count -eq 0) 'deploy-lab.ps1 calls only Get-AzContext and logging commands' -Detail ($unexpected -join ', ')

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
$labUser = 'a1b2c3d4-0000-4000-8000-000000000002'
$fakeState = @{
    Context   = $null
    Forbidden = [System.Collections.Generic.List[string]]::new()
}
Set-Item -Path function:Get-AzContext -Value { $fakeState.Context }
foreach ($name in @('Connect-AzAccount', 'Set-AzContext', 'New-AzResourceGroup', 'New-AzResourceGroupDeployment',
        'New-AzResource', 'Invoke-AzRestMethod', 'Get-AzAccessToken', 'Get-MhhLabUser', 'Update-MhhToken',
        'Invoke-MhhDeploymentWithRegionFallback', 'az', 'fab')) {
    Set-Item -Path "function:$name" -Value ([scriptblock]::Create("`$fakeState.Forbidden.Add('$name')"))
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
    SubscriptionId      = 'b3c4d5e6-0000-4000-8000-000000000003'
    ResourceGroupName   = 'rg-foundations-lab-01'
    PreferredLocation   = @('swedencentral')
    AllowedEntraUserIds = @($labUser)
}

$fakeState.Context = [pscustomobject]@{ Tenant = [pscustomobject]@{ Id = $labTenant } }
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant)) 'resourcegroup: exactly Lab tenant ID and Fabric portal, in order' -Detail "$($run.Failure)"
Write-Check ($run.Warnings.Count -eq 0) 'resourcegroup: no warnings' -Detail ($run.Warnings -join '; ')

$parameters = $baseParameters.Clone()
$parameters.DeploymentType = 'subscription'
$parameters.ResourceGroupName = ''
$run = Invoke-Hook -Parameters $parameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant)) 'subscription: the same two entries'

$parameters = $baseParameters.Clone()
$parameters.AllowedEntraUserIds = @()
$run = Invoke-Hook -Parameters $parameters
Write-Check ($null -eq $run.Failure -and (Test-DashboardEntry -Emitted $run.Emitted -Tenant $labTenant) -and $run.Warnings.Count -eq 1) 'no participant IDs: warns and still emits both entries'

$fakeState.Context = $null
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($run.Failure -match 'No Az context' -and $run.Emitted.Count -eq 0) 'no Az context: fails before emitting anything' -Detail "$($run.Failure)"

$fakeState.Context = [pscustomobject]@{ Tenant = [pscustomobject]@{ Id = 'not-a-tenant-id' } }
$run = Invoke-Hook -Parameters $baseParameters
Write-Check ($run.Failure -match 'No Az context' -and $run.Emitted.Count -eq 0) 'malformed tenant ID: fails before emitting anything' -Detail "$($run.Failure)"

Write-Check ($fakeState.Forbidden.Count -eq 0) 'no Azure, Fabric or platform deployment call in any run' -Detail ($fakeState.Forbidden -join ', ')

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
    $installerState = @{
        ExitCodes    = @{}
        WinGetCalls  = [System.Collections.Generic.List[string]]::new()
        Started      = [System.Collections.Generic.List[object]]::new()
        ProgramFiles = ''
        LocalAppData = ''
    }
    Set-Item -Path function:winget.exe -Value {
        $action = [string]$args[0]
        $id = [string]$args[[array]::IndexOf($args, '--id') + 1]
        $installerState.WinGetCalls.Add("$action $id")
        $code = 0
        if ($installerState.ExitCodes.ContainsKey("$action $id")) { $code = $installerState.ExitCodes["$action $id"] }
        if ($code -eq 0 -and $action -eq 'install') {
            switch ($id) {
                'OpenJS.NodeJS.24' {
                    Write-FakeCommand -Path (Join-Path (Join-Path $installerState.ProgramFiles 'nodejs') 'node.exe') -Output 'v24.22.3'
                    Write-FakeCommand -Path (Join-Path (Join-Path $installerState.ProgramFiles 'nodejs') 'npm.cmd') -Output '11.6.2'
                }
                'GitHub.Copilot' {
                    Write-FakeCommand -Path (Join-Path (Join-Path $installerState.LocalAppData 'GitHubCopilotCLI') 'copilot.exe') -Output '1.0.116'
                }
                'Microsoft.PowerShell' {
                    Write-FakeCommand -Path (Join-Path (Join-Path (Join-Path $installerState.ProgramFiles 'PowerShell') '7') 'pwsh.exe')
                }
            }
        }
        $global:LASTEXITCODE = $code
    }
    Set-Item -Path function:Start-Process -Value {
        param($FilePath, $WorkingDirectory, $ArgumentList)
        $installerState.Started.Add([pscustomobject]@{ FilePath = $FilePath; WorkingDirectory = $WorkingDirectory; ArgumentList = @($ArgumentList) })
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
        try {
            $global:LASTEXITCODE = 0
            $output = (& $installerPath *>&1 | ForEach-Object { "$_" }) -join "`n"
            $exitCode = $LASTEXITCODE
        }
        finally {
            $env:PATH = $saved.Path
            $env:LOCALAPPDATA = $saved.LocalAppData
            $env:ProgramFiles = $saved.ProgramFiles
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

    Write-Check (-not ($installerState.WinGetCalls -like '*OpenJS.NodeJS.LTS*') -and -not ($installerState.WinGetCalls -contains 'upgrade Microsoft.PowerShell')) 'never uses OpenJS.NodeJS.LTS, never updates PowerShell 7 from inside PowerShell 7'

    Remove-Item -Path function:winget.exe, function:Start-Process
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
