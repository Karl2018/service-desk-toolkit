# Windows client scripts

Run on the affected PC. These work in the built-in Windows PowerShell 5.1, so there is nothing to install first.

| Script | Run as | Purpose |
|---|---|---|
| `Get-ClientHealth.ps1` | Affected user, not elevated | Read-only first look: Windows support status, uptime, pending reboot, disk, drivers, network, Entra join and token, Secure Boot certificates, recent crashes. |
| `Clear-TeamsCache.ps1` | Affected user | Close new Teams, save its logs, clear its cache. |
| `Repair-WindowsUpdate.ps1` | Administrator | DISM and SFC, then reset the Windows Update cache. Renames folders, deletes nothing. |

If execution policy blocks a script, allow it for the current window only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
```

Files downloaded from the internet may also need `Unblock-File` once you have read them. A policy set by Group Policy or Intune still wins; don't work around it.
