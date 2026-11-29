# Challenge 2 - Let Copilot prepare your machine

[Previous Challenge](challenge-01.md) - **[Home](../Readme.md)** - [Next Challenge](challenge-03.md)

## Goal

Sign in to Copilot, then let Copilot install, update and sign in to everything else the
bootcamp uses: Git, Python 3.13, Azure CLI, GitHub CLI, Fabric CLI, skills and MCP servers.
Copilot checks what is already there, installs what is missing and verifies each result.

| Start | Finish signal |
|---|---|
| Copilot CLI open from Challenge 1 | Copilot's final status report, skills and MCP servers listed, YOLO off |

Keep your MicroHack dashboard open: you need your lab account and the **Lab tenant ID**.

## Actions

Type the `/` commands into Copilot CLI, not into PowerShell.

1. **Sign in to the Fabric portal once in your browser.** Open the **Fabric portal** link from
   your dashboard and sign in with your lab account. If it asks you to change the password or
   set up a sign-in method, do that now. Use a private window if your browser signs you in with
   another account automatically.

2. **Sign in to Copilot** with your GitHub account, the one that holds your Copilot seat, not
   the lab account:

   ```copilot
   /login
   ```

3. **Turn YOLO on, for this setup prompt only.** The prompt installs many tools. With YOLO,
   Copilot runs every command without asking you first:

   ```copilot
   /allow-all on
   ```

   `/yolo` does the same, and `/allow-all show` shows whether it is on. YOLO lets Copilot run
   any command, change any file and open any URL without asking, so use it only for this
   prompt. If your organization's policy refuses it, skip this step and approve each command.

4. **Run the setup prompt:**

   ```copilot
   execute https://raw.githubusercontent.com/Remc0000/WinterBootcampFoundations/refs/heads/main/copilot%20prompt.md
   ```

5. **Answer Copilot and sign in when it asks.**
   - Give it the **Lab tenant ID** and your lab account's user name from the dashboard.
     Never type a password or token into the chat.
   - For Azure CLI and the Fabric CLI, sign in with your **lab account**.
   - For GitHub CLI, sign in with your **GitHub account**.

6. **Restart Copilot when it asks you to.** Copilot loads new skills and MCP servers only when
   it starts. `/restart` keeps your conversation:

   ```copilot
   /restart
   ```

   Then type `continue` so Copilot verifies the skills and MCP servers and writes its final
   report.

7. **Turn YOLO off.** The later labs ask you to approve each step, so blanket approval must be
   off:

   ```copilot
   /allow-all off
   ```

8. **Check the result yourself:**

   ```copilot
   /allow-all show
   /skills list
   /mcp list
   ```

## Success criteria

- Copilot's final report lists every tool with its version and whether it was updated, and
  explains anything still open.
- `/skills list` includes skills from the Azure, Fabric and Rayfin plugins, for example
  `microsoft-foundry`, `spark-cli` and `rayfin-getting-started`.
- `/mcp list` shows the GitHub, Microsoft Learn and Azure MCP servers connected. The Azure MCP
  server includes the Microsoft Foundry tools. Skills for Fabric also adds Fabric MCP servers,
  such as FabricIQ: Foundations doesn't use them, so don't worry if they aren't connected yet.
- `/allow-all show` reports that YOLO is off.

## If blocked

| You see | Do this |
|---|---|
| `/allow-all on` is refused | Your organization disabled it. Approve each command instead. |
| The browser picks your work or personal account | Choose **Use another account** and sign in with the account Copilot asked for. |
| A new skill or MCP server is missing | Type `/restart`, then `/skills list` and `/mcp list` again. |
| Copilot wants to install `OpenJS.NodeJS.LTS` or Node.js 26 | Say no: the bootcamp uses Node.js 24, the newest line Rayfin supports. |
| `fab` is not recognized after the install | Open a new PowerShell window. If it is still missing, ask Copilot to install the Fabric CLI with Python 3.13, outside the virtual environment. |
| Sign-in fails for the lab account | Note the `AADSTS` code and see Challenge 3's table, or ask your coach. |

**Next:** [Challenge 3 - Check your sign-ins](challenge-03.md).
