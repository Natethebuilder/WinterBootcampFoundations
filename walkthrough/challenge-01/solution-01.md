# Walkthrough Challenge 1 - Install Copilot CLI and the basics

**[Home](../../Readme.md)** - [Next Challenge Solution](../challenge-02/solution-02.md)

This guide is for coaches. It explains what `installCopilot.ps1` does, what a good run looks
like and how to unblock a participant.

## What the installer does

Participants start it from **Windows PowerShell** (5.1). It then:

1. Checks that WinGet exists, and stops if it doesn't.
2. Finds PowerShell 7 (`pwsh` on PATH, or `C:\Program Files\PowerShell\7\pwsh.exe`) and
   installs `Microsoft.PowerShell` if it is missing.
3. Checks for PowerShell 7 updates, still from Windows PowerShell: the PowerShell installer
   needs every PowerShell 7 window closed.
4. Restarts itself in PowerShell 7.
5. Decides what to do about Node.js:

   | Installed | Action |
   |---|---|
   | None, older than 24, or an unreadable version | `winget install OpenJS.NodeJS.24` |
   | 24.x | `winget upgrade OpenJS.NodeJS.24` |
   | 25 or newer | Warns and leaves it alone: the script never downgrades Node.js |

   It never uses `OpenJS.NodeJS.LTS`: that package now follows a newer LTS line than Rayfin
   supports (Node.js 20, 22 and 24).
6. Looks for Copilot CLI in `%LOCALAPPDATA%\GitHubCopilotCLI\copilot.exe` (the winget MSI),
   then on PATH (the winget portable package or npm). It installs `GitHub.Copilot` if neither
   exists and otherwise checks for an update.
7. Refreshes PATH from the saved machine and user values, verifies Copilot CLI, Node.js and
   npm, prints **SETUP COMPLETE** and opens Copilot CLI in a new PowerShell 7 window in
   `C:\WinterBootcamp`.

Every winget call is checked. A failed install stops the script with
`ERROR: winget install for <tool> failed (0x...)` and exit code 1; it never reports success
for it. A failed update check only warns. These codes are not failures:

| Code | Meaning | Treated as |
|---|---|---|
| `0x8A15002B` | No applicable update found | Nothing to do |
| `0x8A150061` | Package already installed | Nothing to do |
| `0x8A150014` | No installed package found, on an update check | Installed another way, for example with npm |
| `0x8A150050` | Upgrade version is unknown, on an update check | Nothing to do |
| `0x8A150109` | Restart to finish installation | Warns: restart Windows after the setup |

## Expected result

```text
==========================================
 SETUP COMPLETE
==========================================

PowerShell
  Version: 7.x.y

Node.js
  Version: v24.x.y

npm
  Version: 11.x.y

GitHub Copilot CLI
  Version: 1.0.x
```

A new PowerShell 7 window then opens with Copilot CLI running.

## Common failures

| Symptom | Cause and fix |
|---|---|
| `ERROR: WinGet is not installed.` | Install **App Installer** from the Microsoft Store. |
| `ERROR: winget install for ... failed (0x...)` | `winget error <code>` explains it. Common causes: a declined administrator prompt, no network, or an organization policy that blocks installs (`0x8A15010F`). Fix and rerun; the script skips what is already done. |
| Node.js 25 or newer warning | The participant installed a newer Node.js. Most tools work, but Rayfin supports Node.js 20, 22 and 24 only. Let them uninstall it in **Settings > Apps** and rerun, or continue if the later labs allow it. |
| `ERROR: copilot.exe could not be found.` | The install succeeded but neither location has Copilot CLI yet. Open a new PowerShell window and rerun. |
| `WARNING: winget upgrade for PowerShell 7 failed` | Other PowerShell 7 windows were open. PowerShell 7 still works, so the participant can continue, and close those windows before the next run. |
| The machine can't install software | Ask the organizers for a cloud development environment. |
