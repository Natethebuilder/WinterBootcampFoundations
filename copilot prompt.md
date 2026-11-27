Turn YOLO on! (for this setup prompt only)

Note for Copilot: you can't change your own permissions. I turn YOLO (allow-all) on myself with `/allow-all on`, or its alias `/yolo`, before I run this prompt. If it's off, or my organization's policy blocks it, ask for my approval as usual. End your final report by reminding me to turn it off with `/allow-all off`: the later bootcamp labs ask me to approve each step.

Prepare this machine for working with Microsoft Fabric, Skills for Fabric, Rayfin, Azure, GitHub Copilot and MCP servers.

Work through the steps below in order.

IMPORTANT:
- First check what is already installed.
- Check the currently installed version and whether an update is needed.
- Do not reinstall tools that are already correctly installed and up to date.
- If something is missing, install it.
- After installation or update, verify that the tool works.
- Use official Microsoft or GitHub documentation where possible.
- Do not assume that an installation, update, authentication or configuration succeeded. Verify it.
- Never ask me for a password, and never print or paste tokens or other secrets. I type passwords only into sign-in windows.

## 1. Check prerequisites

Check whether the following are installed and up to date:

### Git
Check that Git is installed and working.

### Node.js and npm
Check that Node.js and npm are installed and up to date.

Node.js is required by several of the tools used below, including Rayfin and Microsoft Foundry tooling.

The Winter Bootcamp standard is Node.js 24, which `installCopilot.ps1` installs with the WinGet package `OpenJS.NodeJS.24`. Rayfin supports only Node.js 20, 22 and 24, so up to date means the latest 24.x release:
- Update Node.js only within the 24 line, for example with `winget upgrade --id OpenJS.NodeJS.24 --exact`.
- Never install or upgrade `OpenJS.NodeJS.LTS`: it now follows a newer line.
- If a newer line, such as Node.js 26, is installed, don't remove it. Tell me, and explain that Rayfin doesn't support it.

Verify:
- node
- npm
- npx

### Python
Check whether Python 3.13 is installed.

If Python 3.13 is not installed, install it.

Create a Python 3.13 virtual environment for Fabric-related Python tooling.

- Prefer installing Python packages into this virtual environment rather than globally.
- Verify that Python and pip are working from the virtual environment.
- Do not replace another working Python installation unnecessarily.

### Azure CLI
Check whether Azure CLI is installed and whether it needs an update.

Documentation:
https://learn.microsoft.com/en-us/cli/azure/install-azure-cli?view=azure-cli-latest

Verify that the CLI works after installation or update.

### GitHub CLI
Check whether GitHub CLI is installed and whether it needs an update.

Documentation:
https://github.com/cli/cli

Verify that the CLI works after installation or update.

### Fabric CLI
Check whether the Fabric CLI (Python package `ms-fabric-cli`, command `fab`) is installed and whether it needs an update.

Documentation:
https://learn.microsoft.com/en-us/rest/api/fabric/articles/fabric-command-line-interface
https://microsoft.github.io/fabric-cli/

Install or update it with Python 3.13 itself, not inside the virtual environment, so that `fab` works in every new terminal without activating anything: the later bootcamp labs call `fab` directly. For example: `py -3.13 -m pip install --upgrade ms-fabric-cli`.

Verify that `fab --version` works after installation or update.

### Rayfin CLI
Check whether this machine is ready for the Rayfin CLI.

Documentation:
https://learn.microsoft.com/en-us/fabric/apps/cli-reference
https://rayfin.ai/docs/start/installation

Rayfin's documentation installs the Rayfin CLI (`@microsoft/rayfin-cli`) per project, as a dev dependency, and runs it with `npx rayfin` inside that project. Do not install it globally, and do not create a project now: the later labs create their own Rayfin projects. Docker isn't one of Rayfin's installation prerequisites, so don't install Docker for it.

Verify Rayfin's prerequisites instead: Node.js 20, 22 or 24, npm and npx.


## 2. Authentication

When the required CLI tools are installed, verify authentication.

The bootcamp uses two identities. Keep them apart:
- My **lab account**, from my MicroHack dashboard, in the lab tenant: for Azure CLI and the Fabric CLI.
- My **GitHub account**, the one that holds my GitHub Copilot seat: for GitHub CLI. Not the lab account.

Before you sign in to Azure or Fabric, ask me for the **Lab tenant ID** and my lab account's user name. Both are on my MicroHack dashboard.

### Azure CLI
Check whether I am logged in.

If I'm not, or I'm signed in with another account or tenant, run `az login --tenant <Lab tenant ID>` and let me sign in with my lab account in the browser.

Verify the authenticated account and active Azure subscription: the tenant ID must be the Lab tenant ID, and the user must be my lab account.

### Fabric CLI
Check whether I am logged in with the Fabric CLI (`fab auth status`).

If needed, authenticate with the same lab account. `fab auth login --azure-cli` reuses the Azure CLI sign-in above, without a menu. `fab auth login --tenant <Lab tenant ID>` opens an interactive menu instead: if you can't use it, ask me to run it in my own terminal and choose *Interactive with a web browser*.

Verify that authentication succeeded: `fab auth status` shows my lab account and the Lab tenant ID, and `fab ls` runs without an error. An empty list, or only my personal `My workspace.Personal`, is expected: this setup creates nothing in Fabric.

### GitHub CLI
Check whether I am authenticated with GitHub CLI.

If needed, authenticate with my GitHub account.

Verify that authentication succeeded, and that `gh auth status` shows my GitHub account.

### Rayfin
Don't sign in to Rayfin now. Rayfin sign-in (`npx rayfin login --tenant <Lab tenant ID>`) runs inside a Rayfin project, which the later labs create.

Do not assume authentication succeeded just because a login command completed.


## 3. Install or update AI skills

Check whether the following skills are already installed and up to date (`copilot plugin list`).

Install or update them when necessary. Use the `copilot plugin` terminal commands below: they do the same as the `/plugin` slash commands, which only I can type.

Do not maintain duplicate copies of the same skills if an existing installation can simply be updated (`copilot plugin update <plugin>`).


### Azure Skills

https://github.com/microsoft/azure-skills

```
copilot plugin marketplace add microsoft/azure-skills
copilot plugin install azure@azure-skills
```


### Skills for Fabric

https://github.com/microsoft/skills-for-fabric

```
copilot plugin marketplace add microsoft/skills-for-fabric
copilot plugin install fabric-skills@fabric-collection
copilot plugin install powerbi-authoring@fabric-collection
```


### Rayfin / Fabric Apps Skills

https://github.com/microsoft/rayfin/blob/main/skills/rayfin-getting-started/SKILL.md

Use the Rayfin CLI and documentation to determine the current recommended way to install or update the Rayfin agent files and skills.

The getting-started skill comes with the Rayfin plugin:

```
copilot plugin marketplace add microsoft/rayfin
copilot plugin install rayfin@rayfin-skills
```

The Rayfin CLI installs the in-project skill and agent files when a later lab creates a Rayfin project, so there is nothing more to install now.


### Microsoft Foundry Skills

Documentation:
https://learn.microsoft.com/en-us/azure/foundry/how-to/develop/use-microsoft-foundry-skill?tabs=copilot-cli

Check whether the Microsoft Foundry Skill is already available.

Install or update it when necessary using the current recommended installation method from the documentation. For Copilot CLI, that is the Azure Skills plugin above.

Be aware that some Azure/Foundry skill installation methods may also configure Azure MCP and Foundry MCP servers. Do not create duplicate MCP configurations.


## 4. Configure MCP servers

Check whether the following MCP servers are already configured and working.

Do not create duplicate MCP server configurations.


### Microsoft Learn MCP Server

Documentation:
https://learn.microsoft.com/en-us/training/support/mcp

Check whether the Microsoft Learn MCP Server is already configured.

If it is missing, configure it using the current Microsoft documentation. For Copilot CLI, for example: `copilot mcp add --transport http microsoft-learn https://learn.microsoft.com/api/mcp`.

Verify that the MCP server can actually be discovered and used by the coding agent.


### GitHub MCP Server

https://github.com/github/github-mcp-server

Check whether the GitHub MCP Server is already configured. Copilot CLI comes with it already configured, so check that it is enabled rather than adding a second one.

If it is missing, configure it using the current GitHub documentation.

Verify that it can actually be discovered and used by the coding agent.


### Azure / Foundry MCP servers

Check whether installation of the Azure Skills or Microsoft Foundry Skill already configured Azure MCP and/or Foundry MCP servers.

If they are already configured and working, do not configure them again.

Verify that the available MCP servers can actually be discovered and used.


### Restart before you verify

Copilot loads new plugins, skills and MCP servers only when it starts. If sections 3 or 4 installed or changed anything, ask me to type `/restart`, which keeps this conversation. After the restart, verify that the skills and MCP servers are discovered and continue with section 5.


## 5. Final validation

When everything is complete, perform a final validation.

Give me a compact status report containing:

- Tool/component
- Installed version where applicable
- Updated: yes/no
- Authentication status where applicable
- Skills installed and/or updated
- MCP servers configured
- MCP servers successfully discovered
- Any remaining actions, warnings or problems

Specifically verify:

- Git works
- Node.js 24 works
- npm works
- npx works
- Python 3.13 works
- The Python virtual environment works
- Azure CLI works
- Azure CLI authentication works with my lab account in the Lab tenant
- GitHub CLI works
- GitHub authentication works with my GitHub account
- Fabric CLI works, without activating the virtual environment
- Fabric CLI authentication works with my lab account in the Lab tenant, and `fab ls` runs
- Rayfin's prerequisites are met (the later labs install Rayfin in their projects)
- Azure Skills are available
- Skills for Fabric are available
- Rayfin/Fabric Apps skills are available
- Microsoft Foundry Skill is available
- Microsoft Learn MCP is available
- GitHub MCP is available
- Azure/Foundry MCP servers are available if installed

Do not just tell me which commands I should run.

Perform the checks, installation, updates and configuration where possible, then verify the result.

Finally, remind me to turn YOLO off with `/allow-all off`.


## Fabric Apps rule

Whenever I ask you to create, modify or troubleshoot a Microsoft Fabric app:

1. Use the installed Rayfin / Fabric Apps skills.

2. Always check the Rayfin repository for the latest guidance, examples, supported patterns and capabilities:

https://github.com/microsoft/rayfin

3. Also use the current Rayfin CLI documentation:

https://learn.microsoft.com/en-us/fabric/apps/cli-reference

4. Prefer current Rayfin patterns, skills and documentation over assumptions or outdated examples.

5. Before implementing something yourself, check whether Rayfin already provides the required functionality or recommended pattern.