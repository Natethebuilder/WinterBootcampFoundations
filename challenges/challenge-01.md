# Challenge 1 - Install Copilot CLI and the basics

**[Home](../Readme.md)** - [Next Challenge](challenge-02.md)

## Goal

Install the three tools everything else builds on: PowerShell 7, Node.js 24 and GitHub
Copilot CLI. One installer script does it and then opens Copilot for you.

| Start | Finish signal |
|---|---|
| Your own Windows machine | **SETUP COMPLETE**, and Copilot CLI running in a new PowerShell 7 window |

## Actions

1. Open **Windows PowerShell** and paste the following command:

   ```powershell
   mkdir C:\WinterBootcamp -Force; cd C:\WinterBootcamp; irm "https://raw.githubusercontent.com/Remc0000/WinterBootcampFoundations/refs/heads/main/installCopilot.ps1" -OutFile ".\installCopilot.ps1"; powershell.exe -ExecutionPolicy Bypass -File ".\installCopilot.ps1"
   ```

   You can read the script first: [installCopilot.ps1](../installCopilot.ps1).

2. Approve the Windows prompts when an installer asks for administrator permission.

The installer will:

- Check/install PowerShell 7
- Install/update Node.js 24 LTS
- Install/update GitHub Copilot CLI
- Open GitHub Copilot CLI
- Use `C:\WinterBootcamp` as the working directory

It checks what is already there first, so you can run it again at any time. If an install
fails, it stops with a red **ERROR** and the winget error code instead of reporting success:
fix the cause and run the command again.

**Why Node.js 24?** Rayfin, which you use in later labs, supports Node.js 20, 22 and 24 only.
If you already have a newer Node.js, the installer warns you and leaves it alone.

## Success criteria

- The installer ends with **SETUP COMPLETE** and shows the PowerShell 7, Node.js, npm and
  GitHub Copilot CLI versions. Node.js starts with `v24.`, or the installer explained why not.
- A new PowerShell 7 window opens with GitHub Copilot CLI running in `C:\WinterBootcamp`.

## If blocked

| You see | Do this |
|---|---|
| `ERROR: WinGet is not installed.` | Install **App Installer** from the Microsoft Store, then run the command again. |
| `ERROR: winget install for ... failed (0x...)` | Run `winget error <code>` to see what it means. You might have declined an administrator prompt or lost your network connection. Then run the command again. |
| `... needs a Windows restart to finish.` | Restart Windows when the setup is complete, then run the command again. |
| A warning that Node.js is newer than the bootcamp standard | Uninstall that Node.js in **Settings > Apps** and run the command again, or ask your coach whether you can keep it. |
| You can't install software on this machine | Ask your organizers for a cloud development environment. |

**Next:** [Challenge 2 - Let Copilot prepare your machine](challenge-02.md).
