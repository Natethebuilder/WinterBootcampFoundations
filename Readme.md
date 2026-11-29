# Agentic Data Engineering Foundations

**From vibe coding to agentic engineering: set up GitHub Copilot CLI and the tools, skills
and MCP servers your agents use for the rest of the Winter Bootcamp.**

- [MicroHack introduction](#microhack-introduction)
- [MicroHack context](#microhack-context)
- [Objectives](#objectives)
- [General prerequisites](#general-prerequisites)
- [Quick setup](#-quick-setup)
- [Challenges](#challenges)
- [Solutions - Spoiler warning](#solutions---spoiler-warning)
- [For organizers](#for-organizers)

## MicroHack introduction

What if AI didn't just help you write code, but became part of how you engineer?

This hands-on foundation session shows the difference between vibe coding and agentic (data)
engineering, and the building blocks that make agentic development possible. An **agent** plans
and uses tools for you. **Skills** give it instructions for a product or task, **MCP servers**
give it tools and live data, and **CLIs** let it act on Azure, GitHub and Fabric. Together they
give the agent the context, tools and instructions it needs to get real work done.

You also set up your own environment, so you can use these capabilities throughout the rest of
the bootcamp.

| Building block | In this session |
|---|---|
| Agent | GitHub Copilot CLI |
| Skills | Azure Skills (including the Microsoft Foundry skill), Skills for Fabric, Rayfin |
| MCP servers | GitHub, Microsoft Learn and Azure, which includes the Microsoft Foundry tools |
| CLIs | Azure CLI, GitHub CLI, Fabric CLI; Rayfin runs per project in later labs |

## MicroHack context

The live session runs 09:00–10:00 CET. You set up your own Windows machine: an installer
script prepares the basics, then Copilot itself installs and checks everything else, and you
verify the result.

Foundations sets up tools and sign-ins only. It creates nothing in Azure or Fabric: each
later lab provides what it needs.

You use two identities. Keep them apart:

| Identity | Where it comes from | Use it for |
|---|---|---|
| **GitHub account** | Your own GitHub account, which holds the GitHub Copilot seat your organizers arranged | Copilot CLI (`/login`) and GitHub CLI |
| **Lab account** | Your MicroHack dashboard | Azure CLI, Fabric CLI and the Fabric portal; Rayfin in later labs |

Never paste a password or token into a Copilot prompt. You type passwords only into sign-in
windows.

## Objectives

After completing this MicroHack you will be able to:

- Explain the difference between vibe coding and agentic engineering.
- Describe agents, skills, MCP servers and CLIs, and how they fit together.
- Install GitHub Copilot CLI and the CLIs the bootcamp uses, and keep Node.js on a version
  every tool supports.
- Let Copilot install and verify skills and MCP servers, and check its work yourself.
- Sign in to each tool with the right identity and tenant.

## General prerequisites

- A Windows 10 or 11 machine on which you can install software: some installers ask for
  administrator approval. If you can't install software, ask your organizers for a cloud
  development environment instead.
- WinGet, which comes with **App Installer** from the Microsoft Store.
- A GitHub account with the GitHub Copilot seat your organizers arranged for you.
- Your MicroHack dashboard, which lists:
  - your **lab account** and its sign-in details;
  - **Lab tenant ID**: the tenant you sign in to with the lab account;
  - **Fabric portal**: where you sign in to Microsoft Fabric with the lab account.

## 🚀 Quick setup

Open **Windows PowerShell** and paste the following command:

```powershell
mkdir C:\WinterBootcamp -Force; cd C:\WinterBootcamp; irm "https://raw.githubusercontent.com/Remc0000/WinterBootcampFoundations/refs/heads/main/installCopilot.ps1" -OutFile ".\installCopilot.ps1"; powershell.exe -ExecutionPolicy Bypass -File ".\installCopilot.ps1"
```

The installer will:

- Check/install PowerShell 7
- Install/update Node.js 24 LTS
- Install/update GitHub Copilot CLI
- Open GitHub Copilot CLI
- Use `C:\WinterBootcamp` as the working directory


## Open copilot
Login to copilot with your GitHub account:
```copilot
/login
```

Turn YOLO on for the setup prompt only, so Copilot doesn't stop for every install:
```copilot
/allow-all on
```

Install all is needed for the Winter Bootcamps. Keep your dashboard open: Copilot asks for
your **Lab tenant ID** and lab account.
```copilot
execute https://raw.githubusercontent.com/Remc0000/WinterBootcampFoundations/refs/heads/main/copilot%20prompt.md
```

Turn YOLO off again when Copilot has finished:
```copilot
/allow-all off
```

The challenges below walk through the same steps, with checks for each one.

## Challenges

- [Challenge 1 - Install Copilot CLI and the basics](challenges/challenge-01.md) **<- Start here**
- [Challenge 2 - Let Copilot prepare your machine](challenges/challenge-02.md)
- [Challenge 3 - Check your sign-ins](challenges/challenge-03.md)
- [Finish](challenges/finish.md)

## Solutions - Spoiler warning

Coach guides: expected output, decision points, common failures and fixes.

- [Solution 1 - Install Copilot CLI and the basics](./walkthrough/challenge-01/solution-01.md)
- [Solution 2 - Let Copilot prepare your machine](./walkthrough/challenge-02/solution-02.md)
- [Solution 3 - Check your sign-ins](./walkthrough/challenge-03/solution-03.md)

## For organizers

The lab automation in the repository's `labautomation` folder puts the **Lab tenant ID** and
**Fabric portal** on each participant's dashboard and makes participants Readers, not Owners, of
their empty resource group. It deploys nothing. Its README covers lab accounts, licences, the
sign-in requirements for the lab tenant and local testing. The folder is not published to
participants or coaches.

