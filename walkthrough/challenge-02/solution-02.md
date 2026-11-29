# Walkthrough Challenge 2 - Let Copilot prepare your machine

**[Home](../../Readme.md)** - [Next Challenge Solution](../challenge-03/solution-03.md)

This guide is for coaches. The participant runs the setup prompt (`copilot prompt.md` at the
repository root, fetched from its raw URL) and Copilot does the work. Your job is to keep the
identities apart, keep YOLO scoped to this prompt, and check Copilot's report against reality.

## Identities

| Tool | Identity | Tenant |
|---|---|---|
| Copilot CLI (`/login`) | The participant's GitHub account with the Copilot seat organizers arranged | - |
| GitHub CLI (`gh auth login`) | The same GitHub account | - |
| Azure CLI (`az login --tenant <Lab tenant ID>`) | The lab account from the dashboard | Lab tenant |
| Fabric CLI (`fab auth login --azure-cli`, or `--tenant <Lab tenant ID>`) | The lab account | Lab tenant |
| Rayfin (`npx rayfin login --tenant <Lab tenant ID>`) | The lab account, inside a project in a later lab | Lab tenant |

The lab account has no GitHub identity, and personal or work accounts must not be used for
Azure or Fabric. The prompt asks the participant for the **Lab tenant ID** and the lab
account's user name, and never for a password.

## YOLO

`/allow-all on` (alias `/yolo`) lets Copilot run any command, change any file and open any URL
without asking. It saves many approvals during this setup prompt only. `/allow-all show`
reports the state, and `/allow-all off`, or `/reset-allowed-tools`, turns it off. Enterprise
policy can refuse it; then the participant approves each step. Make sure it is off before
anyone leaves: the later labs ask participants to approve each step and not to turn on
blanket approvals.

## What Copilot installs

| Component | How |
|---|---|
| Git, Python 3.13, Azure CLI, GitHub CLI | Checked and, if missing, installed with WinGet |
| Python virtual environment | For Fabric-related Python packages |
| Fabric CLI (`fab`) | `py -3.13 -m pip install --upgrade ms-fabric-cli`, **outside** the virtual environment, so `fab` works in every terminal |
| Rayfin CLI | Not installed: each later lab installs it in its project as a dev dependency. Copilot only checks Node.js 20, 22 or 24, npm and npx. No Docker. |
| Azure Skills, including the Microsoft Foundry skill, and the Azure MCP server, which includes the Foundry tools | `copilot plugin marketplace add microsoft/azure-skills`, `copilot plugin install azure@azure-skills` |
| Skills for Fabric, with the FabricIQ, powerbi-modeling-mcp and fabric-sqlendpoint MCP servers | `copilot plugin marketplace add microsoft/skills-for-fabric`, `copilot plugin install fabric-skills@fabric-collection`, `copilot plugin install powerbi-authoring@fabric-collection` |
| Rayfin getting-started skill | `copilot plugin marketplace add microsoft/rayfin`, `copilot plugin install rayfin@rayfin-skills` |
| Microsoft Learn MCP server | `copilot mcp add --transport http microsoft-learn https://learn.microsoft.com/api/mcp`, if missing |
| GitHub MCP server | Built into Copilot CLI; Copilot only checks it |

Copilot runs the `copilot plugin` and `copilot mcp` terminal commands because only the
participant can type the `/plugin` and `/mcp` slash commands. New plugins and MCP servers load
only after `/restart`, which keeps the conversation; the participant then types `continue`.

Node.js stays on the 24 line. If Copilot proposes `OpenJS.NodeJS.LTS` or Node.js 26, stop it:
that line is newer than Rayfin supports.

## Expected result

Copilot's final report is a status table with every tool's version, whether it was updated,
the sign-in state and the skills and MCP servers it found, followed by a reminder to run
`/allow-all off`. Then:

- `/skills list` includes skills from the Azure, Fabric and Rayfin plugins, such as
  `microsoft-foundry`, `spark-cli` and `rayfin-getting-started`.
- `/mcp list` shows the GitHub, Microsoft Learn and Azure MCP servers connected. The Azure
  Skills plugin configures no separate Foundry MCP server, although Microsoft Learn's Foundry
  skill page still mentions one: the Foundry tools are part of the Azure MCP server. The Fabric
  MCP servers may not be connected yet; Foundations doesn't use them.
- `/allow-all show` reports that allow-all is off.

## Common failures

| Symptom | Cause and fix |
|---|---|
| `execute .../copilot%20prompt.txt` returns 404 | An old link. The prompt is `copilot%20prompt.md`. |
| Skills or MCP servers missing after the install | Copilot wasn't restarted. `/restart`, then `/skills list` and `/mcp list`. |
| `fab` not recognized in a new terminal | It was installed inside the virtual environment. Install it with `py -3.13 -m pip install --upgrade ms-fabric-cli`. |
| Copilot can't use the `fab auth login` menu | Use `fab auth login --azure-cli` after `az login`, or let the participant run `fab auth login --tenant <Lab tenant ID>` in their own terminal. |
| Sign-in shows the participant's work or personal account | Sign in again and choose **Use another account**; `--tenant <Lab tenant ID>` keeps sign-ins in the lab tenant. |
| `AADSTS53003` or *Need admin approval* | Lab tenant policy: see Challenge 3's guide and tell the organizers. |
| `/allow-all on` refused | Enterprise policy disables it. Approve each step instead. |
