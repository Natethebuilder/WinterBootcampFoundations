#Requires -Version 5.1
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'Interactive installer: it writes coloured progress to the console.')]
param()

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host " Winter Bootcamp - Copilot CLI Setup"
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""


# ============================================================
# 0. HELPERS
# ============================================================

# The Winter Bootcamp standard is Node.js 24: Rayfin supports only Node.js 20, 22 and 24.
# winget's OpenJS.NodeJS.LTS package now follows a newer line, so use OpenJS.NodeJS.24.
$nodeStandardMajor = 24
$nodePackageId = "OpenJS.NodeJS.$nodeStandardMajor"

function Get-NodeMajorVersion {
    # Example: v24.11.0 -> 24. Returns $null when the text is not a Node.js version.
    param([string]$VersionText)

    if ($VersionText -match '^\s*v?(\d+)\.\d+\.\d+') {
        return [int]$Matches[1]
    }
    return $null
}

function Get-NodeAction {
    # Install when Node.js is missing or older than the standard and update within the
    # standard line. A newer line is kept: this script never downgrades Node.js.
    param([Nullable[int]]$Major, [int]$StandardMajor)

    if ($null -eq $Major -or $Major -lt $StandardMajor) { return "Install" }
    if ($Major -eq $StandardMajor) { return "Upgrade" }
    return "KeepNewer"
}

function Get-WinGetOutcome {
    # winget exit codes are HRESULTs, seen here as signed 32-bit integers.
    param([int]$ExitCode, [string]$Action)

    switch ($ExitCode) {
        0 { return "Succeeded" }
        -1978335189 { return "NoChange" }          # 0x8A15002B No applicable update found
        -1978335135 { return "NoChange" }          # 0x8A150061 Package already installed
        -1978334967 { return "RestartRequired" }   # 0x8A150109 Restart to finish installation
        -1978335212 {                              # 0x8A150014 No installed package found
            if ($Action -eq "upgrade") { return "NoChange" }
        }
        -1978335152 {                              # 0x8A150050 Upgrade version is unknown
            if ($Action -eq "upgrade") { return "NoChange" }
        }
    }
    return "Failed"
}

function Confirm-WinGetResult {
    # Stops the script when winget fails, so a failed install is never reported as complete.
    # Optional steps, such as update checks, only warn.
    param([int]$ExitCode, [string]$Action, [string]$Label, [switch]$Optional)

    $outcome = Get-WinGetOutcome -ExitCode $ExitCode -Action $Action
    $code = "0x{0:X8}" -f $ExitCode

    if ($outcome -eq "RestartRequired") {
        Write-Host "$Label needs a Windows restart to finish. Restart when the setup is complete." -ForegroundColor Yellow
    }
    elseif ($outcome -eq "Failed" -and $Optional) {
        Write-Host "WARNING: winget $Action for $Label failed ($code). Continuing." -ForegroundColor Yellow
    }
    elseif ($outcome -eq "Failed") {
        Write-Host ""
        Write-Host "ERROR: winget $Action for $Label failed ($code)." -ForegroundColor Red
        Write-Host "Run 'winget error $code' for details, fix the cause and run this script again."
        Write-Host ""
        exit 1
    }

    return $outcome
}

function Get-RefreshedPath {
    # winget installs change the saved PATH, not this session's: merge them.
    param(
        [string]$MachinePath = [Environment]::GetEnvironmentVariable("Path", "Machine"),
        [string]$UserPath = [Environment]::GetEnvironmentVariable("Path", "User"),
        [string]$SessionPath = $env:Path
    )

    $separator = [IO.Path]::PathSeparator
    $entries = @($MachinePath, $UserPath, $SessionPath) -join $separator -split [regex]::Escape($separator) |
        Where-Object { $_ } |
        Select-Object -Unique
    return ($entries -join $separator)
}

function Find-PwshPath {
    $command = Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) {
        return $command.Source
    }

    if ($env:ProgramFiles) {
        $defaultPath = Join-Path (Join-Path (Join-Path $env:ProgramFiles "PowerShell") "7") "pwsh.exe"
        if (Test-Path -LiteralPath $defaultPath -PathType Leaf) {
            return $defaultPath
        }
    }
    return $null
}

function Find-CopilotPath {
    # The winget MSI installs to %LOCALAPPDATA%\GitHubCopilotCLI. The winget portable
    # package and npm put copilot on PATH instead.
    if ($env:LOCALAPPDATA) {
        $msiPath = Join-Path (Join-Path $env:LOCALAPPDATA "GitHubCopilotCLI") "copilot.exe"
        if (Test-Path -LiteralPath $msiPath -PathType Leaf) {
            return $msiPath
        }
    }

    $command = Get-Command copilot -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) {
        return $command.Source
    }
    return $null
}


# ============================================================
# 1. CHECK WINGET
# ============================================================

Write-Host "Checking WinGet..." -ForegroundColor Yellow

if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
    Write-Host ""
    Write-Host "ERROR: WinGet is not installed." -ForegroundColor Red
    Write-Host "Install Microsoft App Installer and run this script again."
    Write-Host ""
    exit 1
}

Write-Host "WinGet found." -ForegroundColor Green


# ============================================================
# 2. CHECK / INSTALL POWERSHELL 7
# ============================================================

Write-Host ""
Write-Host "Checking PowerShell 7..." -ForegroundColor Yellow

$pwshPath = Find-PwshPath

if (-not $pwshPath) {

    Write-Host "PowerShell 7 not found. Installing..." -ForegroundColor Yellow

    winget.exe install `
        --id Microsoft.PowerShell `
        --exact `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements

    $null = Confirm-WinGetResult -ExitCode $LASTEXITCODE -Action install -Label "PowerShell 7"

    $env:Path = Get-RefreshedPath
    $pwshPath = Find-PwshPath
}


if (-not $pwshPath) {
    Write-Host ""
    Write-Host "ERROR: PowerShell 7 could not be found after installation." -ForegroundColor Red
    exit 1
}

Write-Host "PowerShell 7 found:" -ForegroundColor Green
Write-Host "  $pwshPath"


# ============================================================
# 3. UPDATE POWERSHELL 7
# ============================================================

# The PowerShell installer needs every PowerShell 7 window closed, so check for updates
# from Windows PowerShell, before switching.
if ($PSVersionTable.PSVersion.Major -lt 7) {

    Write-Host ""
    Write-Host "Checking for PowerShell 7 updates..." -ForegroundColor Yellow

    winget.exe upgrade `
        --id Microsoft.PowerShell `
        --exact `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements `
        --silent

    $null = Confirm-WinGetResult -ExitCode $LASTEXITCODE -Action upgrade -Label "PowerShell 7" -Optional

    Write-Host "PowerShell update check complete." -ForegroundColor Green
}


# ============================================================
# 4. SWITCH TO POWERSHELL 7
# ============================================================

if ($PSVersionTable.PSVersion.Major -lt 7) {

    Write-Host ""
    Write-Host "Currently running PowerShell $($PSVersionTable.PSVersion)." -ForegroundColor Yellow
    Write-Host "Switching to PowerShell 7..." -ForegroundColor Cyan
    Write-Host ""

    & $pwshPath `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $PSCommandPath

    exit $LASTEXITCODE
}

Write-Host ""
Write-Host "Running PowerShell $($PSVersionTable.PSVersion)" -ForegroundColor Green


# ============================================================
# 5. CHECK NODE.JS
# ============================================================

Write-Host ""
Write-Host "Checking Node.js..." -ForegroundColor Yellow

$nodeCommand = Get-Command node -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
$nodeMajor = $null

if ($nodeCommand) {

    $nodeVersionText = (& $nodeCommand.Source --version | Out-String).Trim()

    # Example: v24.11.0 -> 24
    $nodeMajor = Get-NodeMajorVersion -VersionText $nodeVersionText

    Write-Host "Node.js $nodeVersionText is currently installed." -ForegroundColor Green
}
else {

    Write-Host "Node.js is not installed." -ForegroundColor Yellow
}

$nodeAction = Get-NodeAction -Major $nodeMajor -StandardMajor $nodeStandardMajor

if ($nodeAction -eq "Upgrade") {
    Write-Host "Node.js $nodeStandardMajor LTS is already installed." -ForegroundColor Green
}
elseif ($nodeAction -eq "KeepNewer") {
    Write-Host "Node.js $nodeVersionText is installed." -ForegroundColor Yellow
    Write-Host "Winter Bootcamp standard is Node.js $nodeStandardMajor LTS: Rayfin supports Node.js 20, 22 and 24." -ForegroundColor Yellow
    Write-Host "This script does not downgrade Node.js. To switch, uninstall Node.js $nodeVersionText" -ForegroundColor Yellow
    Write-Host "in Settings > Apps, then run this script again." -ForegroundColor Yellow
}
elseif ($nodeCommand -and $null -ne $nodeMajor) {
    Write-Host "Node.js version is older than the Bootcamp standard." -ForegroundColor Yellow
}
elseif ($nodeCommand) {
    Write-Host "Could not read the Node.js version." -ForegroundColor Yellow
}


# ============================================================
# 6. INSTALL NODE.JS 24 LTS
# ============================================================

if ($nodeAction -eq "Install") {

    Write-Host ""
    Write-Host "Installing Node.js $nodeStandardMajor LTS..." -ForegroundColor Cyan

    winget.exe install `
        --id $nodePackageId `
        --exact `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements

    $null = Confirm-WinGetResult -ExitCode $LASTEXITCODE -Action install -Label "Node.js $nodeStandardMajor LTS"

    Write-Host ""
    Write-Host "Node.js $nodeStandardMajor LTS installation completed." -ForegroundColor Green
}
elseif ($nodeAction -eq "Upgrade") {

    Write-Host ""
    Write-Host "Checking for Node.js $nodeStandardMajor LTS updates..." -ForegroundColor Yellow

    winget.exe upgrade `
        --id $nodePackageId `
        --exact `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements `
        --silent

    $null = Confirm-WinGetResult -ExitCode $LASTEXITCODE -Action upgrade -Label "Node.js $nodeStandardMajor LTS" -Optional

    Write-Host "Node.js update check complete." -ForegroundColor Green
}


# ============================================================
# 7. CHECK / INSTALL COPILOT CLI
# ============================================================

Write-Host ""
Write-Host "Checking GitHub Copilot CLI..." -ForegroundColor Yellow

$copilotPath = Find-CopilotPath

if (-not $copilotPath) {

    Write-Host "GitHub Copilot CLI not found. Installing..." -ForegroundColor Yellow

    winget.exe install `
        --id GitHub.Copilot `
        --exact `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements

    $null = Confirm-WinGetResult -ExitCode $LASTEXITCODE -Action install -Label "GitHub Copilot CLI"
}
else {

    Write-Host "GitHub Copilot CLI is already installed." -ForegroundColor Green
    Write-Host "Checking for updates..." -ForegroundColor Yellow

    winget.exe upgrade `
        --id GitHub.Copilot `
        --exact `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements `
        --silent

    $copilotUpgradeExitCode = $LASTEXITCODE
    $null = Confirm-WinGetResult -ExitCode $copilotUpgradeExitCode -Action upgrade -Label "GitHub Copilot CLI" -Optional

    if ($copilotUpgradeExitCode -eq -1978335212) {
        Write-Host "This Copilot CLI was not installed with winget. Update it the way you installed it," -ForegroundColor Yellow
        Write-Host "for example: npm install -g @github/copilot" -ForegroundColor Yellow
    }
}


# ============================================================
# 8. VERIFY COPILOT.EXE
# ============================================================

Write-Host ""
Write-Host "Checking Copilot executable..." -ForegroundColor Yellow

$env:Path = Get-RefreshedPath
$copilotPath = Find-CopilotPath

if (-not $copilotPath) {

    Write-Host ""
    Write-Host "ERROR: copilot.exe could not be found." -ForegroundColor Red
    Write-Host "Expected:"
    Write-Host "  $env:LOCALAPPDATA\GitHubCopilotCLI\copilot.exe, or copilot on PATH"
    Write-Host "Open a new PowerShell window and run this script again."

    exit 1
}

Write-Host "GitHub Copilot CLI found:" -ForegroundColor Green
Write-Host "  $copilotPath"


# ============================================================
# 9. GET COPILOT VERSION
# ============================================================

Write-Host ""
Write-Host "Checking Copilot version..." -ForegroundColor Yellow

$copilotVersion = (& $copilotPath --version 2>&1 | Out-String).Trim()

Write-Host "Copilot version: $copilotVersion" -ForegroundColor Green


# ============================================================
# 10. VERIFY NODE.JS AFTER INSTALLATION
# ============================================================

Write-Host ""
Write-Host "Checking Node.js installation..." -ForegroundColor Yellow

# Normal Node.js installation location on Windows, unless node is on PATH
$nodePath = Join-Path (Join-Path "$env:ProgramFiles" "nodejs") "node.exe"
$npmPath = Join-Path (Join-Path "$env:ProgramFiles" "nodejs") "npm.cmd"

$nodeCommand = Get-Command node -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($nodeCommand) {
    $nodePath = $nodeCommand.Source
}

$npmCommand = Get-Command npm -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($npmCommand) {
    $npmPath = $npmCommand.Source
}

if (Test-Path -LiteralPath $nodePath -PathType Leaf) {

    $nodeVersion = (& $nodePath --version | Out-String).Trim()

    Write-Host "Node.js version: $nodeVersion" -ForegroundColor Green

}
else {

    $nodeVersion = "Installed - restart terminal to refresh PATH"

    Write-Host "Node.js was installed but is not visible in this session yet." -ForegroundColor Yellow
}


if (Test-Path -LiteralPath $npmPath -PathType Leaf) {

    $npmVersion = (& $npmPath --version | Out-String).Trim()

    Write-Host "npm version: $npmVersion" -ForegroundColor Green

}
else {

    $npmVersion = "Installed with Node.js"
}


# ============================================================
# 11. SETUP COMPLETE
# ============================================================

Write-Host ""
Write-Host "==========================================" -ForegroundColor Green
Write-Host " SETUP COMPLETE"
Write-Host "==========================================" -ForegroundColor Green
Write-Host ""

Write-Host "PowerShell" -ForegroundColor Cyan
Write-Host "  Version: $($PSVersionTable.PSVersion)"

Write-Host ""

Write-Host "Node.js" -ForegroundColor Cyan
Write-Host "  Version: $nodeVersion"

Write-Host ""

Write-Host "npm" -ForegroundColor Cyan
Write-Host "  Version: $npmVersion"

Write-Host ""

Write-Host "GitHub Copilot CLI" -ForegroundColor Cyan
Write-Host "  Version: $copilotVersion"

Write-Host ""


# ============================================================
# 12. OPEN COPILOT IN NEW POWERSHELL 7 WINDOW
# ============================================================

Write-Host "Opening GitHub Copilot CLI..." -ForegroundColor Cyan
Write-Host ""

$command = "& '" + $copilotPath.Replace("'", "''") + "'"

Start-Process `
    -FilePath $pwshPath `
    -WorkingDirectory (Get-Location).Path `
    -ArgumentList "-NoExit", "-Command", $command

Write-Host "New PowerShell 7 window opened." -ForegroundColor Green
Write-Host "GitHub Copilot CLI should now be running there." -ForegroundColor Green
Write-Host ""
