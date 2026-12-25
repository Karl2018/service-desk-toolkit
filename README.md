# Service Desk Toolkit

[![Tests](https://github.com/Karl2018/service-desk-toolkit/actions/workflows/tests.yml/badge.svg)](https://github.com/Karl2018/service-desk-toolkit/actions/workflows/tests.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

PowerShell tools and step-by-step runbooks for the tickets a service desk sees every day, across Microsoft 365, Entra ID, Exchange Online and Windows 11.

By **Karl McKay-Ritchie** · [karlmckay-ritchie.com](https://karlmckay-ritchie.com)

## What this covers

| Area | In this repo |
|---|---|
| **Identity and access** | [Sign-in failure triage](entra/Get-SignInTriage.ps1), [Entra Connect sync](entra/Invoke-EntraDeltaSync.ps1), MFA and Conditional Access steps |
| **Microsoft 365** | [Calendar permissions](exchange/Set-CalendarSharing.ps1), [Teams cache](client/Clear-TeamsCache.ps1), Outlook, OneDrive and activation steps |
| **Windows support** | [PC health check](client/Get-ClientHealth.ps1), [Windows Update repair](client/Repair-WindowsUpdate.ps1), BitLocker and Secure Boot steps |
| **Security** | Identity checks before resets, suspected compromise steps, `-WhatIf` before changes |
| **Documentation** | [Troubleshooting runbook](docs/troubleshooting.md), [upcoming Microsoft changes](docs/microsoft-changes.md) |
| **Automation** | [Pester tests](tests/Toolkit.Tests.ps1) and linting on Windows for every change |

## Common fixes

| Ticket | First steps |
|---|---|
| **"I can't sign in"** | Verify the caller. Run `Get-SignInTriage.ps1`, then act on the error code. [Steps](docs/troubleshooting.md#sign-in-and-mfa) |
| **"I've got a new phone and MFA won't work"** | Verify the caller. Issue a Temporary Access Pass, re-register, remove the old method. [Steps](docs/troubleshooting.md#sign-in-and-mfa) |
| **"Outlook won't open"** | Try Outlook on the web. Classic: `outlook.exe /safe`, then add-ins. New: Repair, then Reset. [Steps](docs/troubleshooting.md#outlook-and-email) |
| **"Teams is blank"** | Try the web version. If only the app fails, run `Clear-TeamsCache.ps1`. [Steps](docs/troubleshooting.md#teams) |
| **"Updates keep failing"** | Restart, check for a known issue, then run `Repair-WindowsUpdate.ps1`. [Steps](docs/troubleshooting.md#windows-update) |
| **"My PC is slow"** | Run `Get-ClientHealth.ps1`: uptime, disk space, pending restart, recent crashes. [Steps](docs/troubleshooting.md#crashes-and-slow-pcs) |
| **"No internet" or VPN down** | `ipconfig /all`, then gateway, DNS and port 443 in that order. [Steps](docs/troubleshooting.md#network-wi-fi-and-vpn) |
| **"I keep getting MFA prompts I didn't ask for"** | Treat it as a security incident. [Steps](docs/troubleshooting.md#suspected-compromise) |

## See it work

One command gives a first look at a PC, with a next step for each problem:

```powershell
.\client\Get-ClientHealth.ps1 | Format-Table Status, Check, Detail
```

Example output (illustrative):

```text
Status Check                    Detail
------ -----                    ------
FAIL   Windows version          Microsoft Windows 11 Pro build 26100 - updates ended 2026-10-13
WARN   Uptime                   9 days since last boot
OK     Pending reboot           None
WARN   System drive space       12 GB free of 256 GB
INFO   Entra join               Entra joined
OK     Entra device health      SUCCESS
FAIL   Primary Refresh Token    No PRT for the user running this script
```

## How it's built

- **Safe by default.** `Get-` scripts only read. Everything else supports `-WhatIf`.
- **Reversible where possible.** The update repair renames folders rather than deleting them. The Teams script saves the logs first.
- **Ticket-ready.** Output is made to be pasted into a ticket.
- **Tested.** Every change is linted and tested on Windows. The health check and update cache reset also run for real on a clean Windows Server machine. Microsoft 365 commands are simulated in the tests, so try those in a test tenant first.

## Getting started

```powershell
git clone https://github.com/Karl2018/service-desk-toolkit.git
cd service-desk-toolkit
Get-Help .\exchange\Set-CalendarSharing.ps1 -Full
```

| Scripts | Need |
|---|---|
| `client` | Windows PowerShell 5.1 (built in) or PowerShell 7 |
| `exchange` | PowerShell 7, `ExchangeOnlineManagement`, and a `Connect-ExchangeOnline` session |
| `entra\Invoke-EntraDeltaSync.ps1` | PowerShell 7, and WinRM access to the Entra Connect server if run remotely. `-VerifyUser` also needs `Microsoft.Graph.Users` |
| `entra\Get-SignInTriage.ps1` | PowerShell 7, `Microsoft.Graph.Users`, `Microsoft.Graph.Reports`, the `User.Read.All` and `AuditLog.Read.All` scopes, and Entra ID P1 or P2 |

These scripts change live tenants and PCs. Read the help and use `-WhatIf` before running one for the first time.

## Licence

[MIT](LICENSE)
