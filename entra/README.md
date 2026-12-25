# Entra ID / Entra Connect scripts

Scripts that operate against Entra ID or the on-prem Entra Connect (AAD Sync) server.

| Script | Purpose |
|---|---|
| `Invoke-EntraDeltaSync.ps1` | Trigger a delta sync from the Entra Connect server (locally or remotely via WinRM), optionally verify a specific user landed in the cloud. |
| `Get-SignInTriage.ps1` | Read-only. Show a user's account state and recent failed sign-ins, with common error codes explained. |
