# service-desk-toolkit

PowerShell scripts I actually use on the service desk, cleaned up and made repeatable. Focused on Microsoft 365 / Entra ID / Exchange Online / AD Sync and the Windows PCs that use them.

Written to be safe against production tenants: everything that changes something supports `-WhatIf` and logs what it's doing, and output is made to be pasted into the ticket.

## Start here

- **[Troubleshooting runbook](docs/troubleshooting.md)**: step-by-step fixes for sign-in, Outlook, Teams, Office, OneDrive, Windows Update, network, crashes, BitLocker, printing and suspected compromise.
- **[Microsoft changes that cause tickets](docs/microsoft-changes.md)**: current deadlines and retirements.

## What's inside

| Script | Purpose |
|---|---|
| [`client/Get-ClientHealth.ps1`](client/Get-ClientHealth.ps1) | Read-only first look at a Windows PC: support status, disk, reboot, network, Entra token, Secure Boot certificates, crashes. |
| [`client/Clear-TeamsCache.ps1`](client/Clear-TeamsCache.ps1) | Clear the new Teams cache for the current user, saving the logs first. |
| [`client/Repair-WindowsUpdate.ps1`](client/Repair-WindowsUpdate.ps1) | Run DISM and SFC, then reset the Windows Update cache. |
| [`entra/Get-SignInTriage.ps1`](entra/Get-SignInTriage.ps1) | Read-only: account state and recent failed sign-ins, with common error codes explained. |
| [`entra/Invoke-EntraDeltaSync.ps1`](entra/Invoke-EntraDeltaSync.ps1) | Trigger a delta sync on the Entra Connect server, optionally verify a specific user landed in the cloud. |
| [`exchange/Set-CalendarSharing.ps1`](exchange/Set-CalendarSharing.ps1) | Grant, change, or revoke calendar permissions on a user's mailbox. Handles non-English folder names and `Add-` vs `Set-` correctly. |

## Prerequisites

- PowerShell 7+ for the Entra and Exchange scripts. The `client` scripts also run in the built-in Windows PowerShell 5.1.
- `ExchangeOnlineManagement` module + active `Connect-ExchangeOnline` session — for the Exchange scripts
- WinRM access to the Entra Connect server if triggering sync remotely
- `Microsoft.Graph.Users` module + `Connect-MgGraph` session — for sync verification and sign-in triage
- `Microsoft.Graph.Reports` module, the `AuditLog.Read.All` scope and Entra ID P1 or P2: for sign-in triage

## Running

Every script has full comment-based help:

```powershell
Get-Help .\exchange\Set-CalendarSharing.ps1 -Full
```

The `Get-` scripts only read. Every other script supports `-WhatIf`. Use `-WhatIf` first on anything you haven't run before.

## Safety

Apart from the `Get-` scripts, these change live tenants and PCs. Nothing here is idempotent — running it does the thing. Read the help, use `-WhatIf`, and know what you're changing before you commit to it.

## Author

Karl McKay-Ritchie — [karlmckay-ritchie.com](https://karlmckay-ritchie.com)
