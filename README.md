# service-desk-toolkit

PowerShell scripts I actually use on the service desk, cleaned up and made repeatable. Focused on Microsoft 365 / Entra ID / Exchange Online / AD Sync.

Written to be safe against production tenants: everything destructive supports `-WhatIf`, every script logs what it's doing, and each one produces a before/after where it makes sense so you have something to paste into the ticket.

## What's inside

| Script | Purpose |
|---|---|
| [`entra/Invoke-EntraDeltaSync.ps1`](entra/Invoke-EntraDeltaSync.ps1) | Trigger a delta sync on the Entra Connect server, optionally verify a specific user landed in the cloud. |
| [`exchange/Set-CalendarSharing.ps1`](exchange/Set-CalendarSharing.ps1) | Grant, change, or revoke calendar permissions on a user's mailbox. Handles non-English folder names and `Add-` vs `Set-` correctly. |

## Prerequisites

- PowerShell 7+
- `ExchangeOnlineManagement` module + active `Connect-ExchangeOnline` session — for the Exchange scripts
- WinRM access to the Entra Connect server if triggering sync remotely
- `Microsoft.Graph.Users` module + `Connect-MgGraph` session — only if you use the sync verification feature

## Running

Every script has full comment-based help:

```powershell
Get-Help .\exchange\Set-CalendarSharing.ps1 -Full
```

Every script supports `-WhatIf` and `-Verbose`. Use `-WhatIf` first on anything you haven't run before.

## Safety

These scripts change live tenant state. Nothing here is idempotent — running it does the thing. Read the help, use `-WhatIf`, and know what you're changing before you commit to it.

## Author

Karl McKay-Ritchie — [karlmckay-ritchie.com](https://karlmckay-ritchie.com)
