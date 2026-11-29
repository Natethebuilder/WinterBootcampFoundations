# Walkthrough Challenge 3 - Check your sign-ins

**[Home](../../Readme.md)**

This guide is for coaches. The participant checks, in a new PowerShell 7 window, that each
tool is signed in with the right identity. Foundations creates nothing in Azure or Fabric, so
this is a sign-in check only.

## Expected output

`az account show --query "{tenant:tenantId, user:user.name}" --output table`:

```text
Tenant                                User
------------------------------------  ---------------------------------
<Lab tenant ID from the dashboard>    <lab account from the dashboard>
```

The lab account can see one subscription, as Reader. The platform gives each participant an
empty resource group, and the lab makes them its Reader, not its Owner, so they can't create
Azure resources. Foundations needs none.

`fab auth status` starts with `✓ Logged in to app.fabric.microsoft.com` and lists:

| Key | Expected value |
|---|---|
| `account` | The lab account |
| `tenant_id` | The **Lab tenant ID** |
| `authentication_mode` | `Azure CLI`, only when the participant used `fab auth login --azure-cli` |

`fab ls` runs without an error. An empty list, or only `My workspace.Personal`, is correct.

`gh auth status` shows the participant's GitHub account, not the lab account.

Rayfin needs no sign-in yet: the later labs run `npx rayfin login --tenant <Lab tenant ID>`
inside their projects.

## Common failures

| Symptom | Cause and fix |
|---|---|
| Another tenant or account in `az account show` | `az login --tenant <Lab tenant ID>` and pick the lab account. |
| `AADSTS50020` | The participant signed in with an account from another tenant. Sign in again with the lab account. |
| `AADSTS53003` | A Conditional Access policy in the lab tenant blocks sign-in from the participant's device. Organizers fix the policy; the participant can't. |
| *Need admin approval*, `AADSTS65001` or `AADSTS90094` on `fab auth login` | The lab tenant restricts user consent. `fab auth login --azure-cli` reuses the Azure CLI token and avoids it. Report it to the organizers. |
| `[AuthenticationFailed] Encrypted cache error` | The Fabric CLI can't encrypt its token cache on this machine. `fab config set encryption_fallback_enabled true` stores it unencrypted: acceptable on the participant's own machine, not on a shared one. |
| `fab ls` fails with an authorization or license error | Check that the lab account can open the **Fabric portal**. If the portal also fails, the account may not have its license yet: tell the organizers. |
| `gh auth status` shows the wrong account | `gh auth logout`, then `gh auth login` with the GitHub account. |
