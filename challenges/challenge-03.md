# Challenge 3 - Check your sign-ins

[Previous Challenge](challenge-02.md) - **[Home](../Readme.md)** - [Next Challenge](finish.md)

## Goal

Check for yourself that each tool is signed in with the right identity. Copilot already
reported its results, but an agent's report is not proof: run the checks yourself.

| Start | Finish signal |
|---|---|
| The tools from Challenge 2 | Azure CLI and the Fabric CLI on your lab account in the lab tenant, GitHub CLI on your GitHub account |

This is a sign-in check only. Foundations creates nothing in Fabric, so an empty list is the
expected result.

## Actions

Open a **new PowerShell 7 window** and type these commands there, not into the Copilot chat.
Replace `<Lab tenant ID>` with the value from your dashboard.

1. **Azure CLI**:

   ```powershell
   az account show --query "{tenant:tenantId, user:user.name}" --output table
   ```

   The tenant must be your **Lab tenant ID** and the user your lab account. If it is not, or
   you are not signed in, sign in again and pick your lab account:

   ```powershell
   az login --tenant <Lab tenant ID>
   ```

   If it asks you to select a subscription, press Enter to keep the default.

2. **Fabric CLI**:

   ```powershell
   fab auth status
   ```

   `account` must be your lab account and `tenant_id` your **Lab tenant ID**. If not, sign in
   again, choose **Interactive with a web browser** and pick your lab account:

   ```powershell
   fab auth login --tenant <Lab tenant ID>
   ```

   Then list what your lab account can see in Fabric:

   ```powershell
   fab ls
   ```

   It must run without an error. An empty list, or only your personal `My workspace.Personal`,
   is fine: each later lab provides what it needs.

3. **GitHub CLI**:

   ```powershell
   gh auth status
   ```

   It must show your GitHub account, the one you use for Copilot.

4. **Rayfin**: nothing to sign in to yet. Rayfin is installed in each project, and you sign in
   with `npx rayfin login --tenant <Lab tenant ID>` inside the project a later lab creates.

## Success criteria

- `az account show`: your lab account, in the lab tenant.
- `fab auth status`: your lab account, in the lab tenant, and `fab ls` runs without an error.
- `gh auth status`: your GitHub account.

## If blocked

| You see | Do this |
|---|---|
| `AADSTS50020` or *account does not exist in tenant* | You signed in with another account. Sign in again with your lab account. |
| `AADSTS53003` or *blocked by Conditional Access* | The lab tenant's policy blocks this sign-in. Ask your coach. |
| *Need admin approval*, `AADSTS65001` or `AADSTS90094` for the Fabric CLI | Run `fab auth login --azure-cli` instead: it reuses your Azure CLI sign-in. Tell your coach. |
| `[AuthenticationFailed] Encrypted cache error` from `fab` | Run `fab config set encryption_fallback_enabled true`, then sign in again. The Fabric CLI then stores its tokens unencrypted, so do this on your own machine only. |
| `fab` or `az` is not recognized | Open a new PowerShell window. If it is still missing, rerun the setup prompt from Challenge 2. |
| `gh auth status` shows the wrong account | Run `gh auth login` and sign in with your GitHub account. |

**Next:** [Finish](finish.md).
