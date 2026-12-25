# Troubleshooting runbook

Steps for the most common tickets, quickest and safest first. Stop when it's fixed.

Checked December 2026. Dates and deadlines live in [microsoft-changes.md](microsoft-changes.md).

- [Start here](#start-here)
- [Tools](#tools)
- [Sign-in and MFA](#sign-in-and-mfa)
- [Outlook and email](#outlook-and-email)
- [Teams](#teams)
- [Office apps and activation](#office-apps-and-activation)
- [OneDrive](#onedrive)
- [Windows Update](#windows-update)
- [Network, Wi-Fi and VPN](#network-wi-fi-and-vpn)
- [Crashes and slow PCs](#crashes-and-slow-pcs)
- [BitLocker and Secure Boot](#bitlocker-and-secure-boot)
- [Printing](#printing)
- [Suspected compromise](#suspected-compromise)
- [Escalating](#escalating)

## Start here

1. **Scope.** One user, one device, one site or everyone? If several people report it, check **Microsoft 365 admin center > Health > Service health** before touching a PC.
2. **Exact error.** Get the code and a screenshot, plus when it last worked and what changed.
3. **Isolate.** Same user on another device? Another user on this device? The web version of the app? Another network, such as a phone hotspot?
4. **Restart**, not Shut down.
5. **Run the health check** as the affected user:

   ```powershell
   .\client\Get-ClientHealth.ps1 | Format-Table -Wrap
   ```

Works on the web but not in the desktop app: it's the client. Fails in both: it's the account, licence, policy or service.

## Tools

| Tool | Use it for | Start it |
|---|---|---|
| Get Help | Guided troubleshooters on one PC. Replaces SaRA. | Start > Get Help |
| [Get Help command line](https://learn.microsoft.com/troubleshoot/microsoft-365/admin/miscellaneous/get-help-command-line-overview) | Scripted Office and classic Outlook diagnostics | `GetHelpCmd.exe` ([download](https://aka.ms/SaRA_EnterpriseVersionFiles)) |
| [Remote Connectivity Analyzer](https://testconnectivity.microsoft.com) | Autodiscover, mail flow, message header analysis | Browser |
| [Microsoft 365 connectivity test](https://connectivity.office.com) | Network path to Microsoft 365 | Browser |
| Entra sign-in logs | Why a sign-in failed | `entra\Get-SignInTriage.ps1`, or Entra admin center |
| `dsregcmd /status` | Device join and token state | Command Prompt, as the user |
| Reliability Monitor | Timeline of crashes and installs | `perfmon /rel` |
| [Sysinternals](https://learn.microsoft.com/sysinternals/) | Process Explorer, Autoruns, Process Monitor | Download |
| [Windows release health](https://learn.microsoft.com/windows/release-health/) | Known issues by Windows version | Browser |

Download `GetHelpCmd.exe` fresh each time you need it: every build stops working 90 days after it was created. It does not cover new Outlook or new Teams.

| Scenario | Command | Elevated |
|---|---|---|
| Scan classic Outlook | `GetHelpCmd.exe -S ExpertExperienceAdminTask -AcceptEula` | No |
| Scan calendar | `GetHelpCmd.exe -S OutlookCalendarCheckTask -AcceptEula` | No |
| Fix Teams meeting add-in | `GetHelpCmd.exe -S TeamsAddinScenario -AcceptEula -CloseOutlook` | No |
| Fix Office activation | `GetHelpCmd.exe -S OfficeActivationScenario -AcceptEula -CloseOffice` | Yes |
| Reset Office activation | `GetHelpCmd.exe -S ResetOfficeActivation -AcceptEula -CloseOffice` | Yes |
| Remove Microsoft 365 Apps | `GetHelpCmd.exe -S OfficeScrubScenario -AcceptEula -OfficeVersion M365` | Yes |

The `-Close` switches close apps without waiting. Get the user to save first.

## Sign-in and MFA

**Verify who you're talking to before any password or MFA reset.** Use your organisation's process, not caller ID. Helpdesk impersonation is a common way in.

1. Look up the failure:

   ```powershell
   .\entra\Get-SignInTriage.ps1 -UserPrincipalName jane.doe@contoso.com
   ```

2. Act on the code:

   | Code | Meaning | Do |
   |---|---|---|
   | 50126 | Wrong password | Retype, check Caps Lock, then reset |
   | 50053 | Locked out or blocked IP | Find old saved passwords (phones, mapped drives), wait or reset |
   | 50055 | Password expired | Reset |
   | 50057 | Account disabled | Confirm why before enabling |
   | 50072, 50079 | MFA not registered | Send to [My Security Info](https://aka.ms/mysecurityinfo) |
   | 500121 | MFA failed or denied | If the user didn't start it, go to [Suspected compromise](#suspected-compromise) |
   | 53000, 53001 | Device not compliant or not joined | Check Intune, then `dsregcmd /status` |
   | 53003 | Conditional Access block | Read the policy name in the log. Don't add exclusions yourself |

3. **New or lost phone:** after verifying identity, issue a Temporary Access Pass (Entra admin center > user > Authentication methods) if your tenant allows it. The user then registers the new device themselves. Remove the old method.
4. **Synced account:** check the AD account for lockout and expiry too. For a change that hasn't reached the cloud, use `entra\Invoke-EntraDeltaSync.ps1`.

**Constant prompts, or no single sign-on on a work PC.** Run `dsregcmd /status` as the user, not elevated:

| Field | Want | If not |
|---|---|---|
| `AzureAdJoined` | YES | Check enrolment. Hybrid: check line of sight to a domain controller |
| `DeviceAuthStatus` | SUCCESS | Device disabled or deleted in Entra |
| `AzureAdPrt` | YES | Lock and unlock while online. Read the error under it |
| `WamDefaultSet` | YES | Sign out of Windows and in again |

Re-joining the device (`dsregcmd /leave`) is a last resort. Before it, have a working local administrator password and the BitLocker recovery key, and take advice on how your devices enrol.

## Outlook and email

1. Try [Outlook on the web](https://outlook.office.com). If it fails there too, look at licence, mailbox and service health, not the PC.
2. Establish which Outlook it is. Fixes for one don't apply to the other.

**New Outlook:** Settings > Apps > Installed apps > Outlook > Advanced options > **Repair**, then **Reset**. It has no COM add-ins, so an add-in that "disappeared" after switching may only exist in classic.

**Classic Outlook:**

1. Start with `outlook.exe /safe`. If that works, disable add-ins one at a time (File > Options > Add-ins).
2. Check for **Working Offline** in the status bar (Send/Receive tab).
3. Run the Outlook scan from [Tools](#tools).
4. Create a new profile: Control Panel > Mail > Show Profiles > Add. Keep the old one until the user confirms nothing is missing.
5. Before removing a profile or an OST, check for local-only data: PSTs, "This computer only" folders, unsent mail.

**Missing or undelivered mail:** run a message trace in the Exchange admin center (Mail flow > Message trace), then check Defender quarantine, inbox rules and forwarding.

**Shared mailbox missing:** permission changes can take up to an hour. Check it's Full Access, restart Outlook, or add it by hand.

**Calendar permissions:** `exchange\Set-CalendarSharing.ps1`.

**Scanner, printer or app stopped sending mail:** it may be using SMTP AUTH with a password, which Microsoft is turning off by default. See [microsoft-changes.md](microsoft-changes.md). Prefer OAuth or an SMTP relay connector to re-enabling it.

**Third-party mail or calendar app stopped working:** check whether it uses Exchange Web Services, which is being switched off. Same page.

## Teams

1. Try [teams.microsoft.com](https://teams.microsoft.com). If that fails too, it isn't the client.
2. Quit Teams from the system tray and reopen it. Check for updates (Settings and more > Settings > About).
3. **No sound, mic or camera:** Teams Settings > Devices > make a test call. Then Windows Settings > Privacy & security > Microphone / Camera, and close other apps using the device.
4. **Blank window or stuck client only:** clear the cache.

   ```powershell
   .\client\Clear-TeamsCache.ps1 -WhatIf
   ```

   **Don't clear it for missing messages, chat history, missing channels or wrong unread counts.** Microsoft says it won't fix those and it deletes the logs needed to diagnose them.
5. **Poor calls:** test on a wired connection and off the VPN, then look at the call in Teams admin center > Users > the user > Meetings & calls.
6. **No Teams Meeting button in classic Outlook:** run the add-in fix from [Tools](#tools).

## Office apps and activation

1. File > Account: right account, right licence? Sign out and in again.
2. Check the licence is assigned, and that the user isn't over the device limit.
3. Run the activation fix from [Tools](#tools), then the reset if that fails.
4. **One app crashing:** start it in safe mode (`winword /safe`, `excel /safe`) and disable add-ins.
5. **Repair:** Settings > Apps > Installed apps > Microsoft 365 > Modify > **Quick Repair**, then **Online Repair** (reinstalls, needs good internet).

## OneDrive

1. Click the cloud icon and read the actual error. Check storage quota at both ends.
2. Check for unsupported names, very long paths, or a file open elsewhere.
3. Pause and resume syncing, then quit and restart OneDrive.
4. Reset it. Files are kept, but it re-syncs everything:

   ```powershell
   & "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe" /reset
   ```

   If that path doesn't exist, look in `C:\Program Files\Microsoft OneDrive`.
5. **Deleted files:** OneDrive on the web > Recycle bin, or Settings > Restore your OneDrive.

Never unlink or delete the local folder until you've confirmed the files are visible on the web.

## Windows Update

1. Restart, check free space (20 GB for a feature update) and try again.
2. Search the error code and KB on [Windows release health](https://learn.microsoft.com/windows/release-health/) **before** repairing anything.
3. Managed PC: check the Intune or WSUS policy isn't holding the update back.
4. Repair and reset, from an elevated window:

   ```powershell
   .\client\Repair-WindowsUpdate.ps1 -WhatIf
   .\client\Repair-WindowsUpdate.ps1
   ```

5. Still failing: Settings > System > Recovery > **Fix problems using Windows Update** (Reinstall now) keeps files, apps and settings.

> **Known issue, December 2026:** KB5135566 failing with `0x800f081f` on Windows 11. Microsoft lists it as mitigated, with affected PCs repairing themselves automatically. Give the PC time online before trying repairs. ([release health](https://learn.microsoft.com/windows/release-health/status-windows-11-26h2))

## Network, Wi-Fi and VPN

Work outwards from the PC:

```powershell
ipconfig /all                                            # 169.254.x.x means no DHCP
Test-NetConnection 192.168.1.1                           # your gateway, from ipconfig
Resolve-DnsName login.microsoftonline.com                # DNS
Test-NetConnection login.microsoftonline.com -Port 443   # HTTPS out
```

- **Address starts 169.254:** cable, port, Wi-Fi or DHCP. Try `ipconfig /release` then `ipconfig /renew` (not over a remote session, you'll cut yourself off).
- **IPs work, names don't:** `ipconfig /flushdns`, then check the DNS servers and VPN DNS.
- **Wi-Fi drops:** forget and rejoin, update the driver from the manufacturer, then read the report from `netsh wlan show wlanreport`.
- **Corporate Wi-Fi rejects the device:** look for an expired certificate in `certmgr.msc` or `certlm.msc`.
- **VPN:** prove the internet works first, then check time and date, credentials, MFA and client version. Try a phone hotspot to rule out the home router.
- **Last resort:** Settings > Network & internet > Advanced network settings > Network reset. Removes saved Wi-Fi and may break VPN clients.

## Crashes and slow PCs

1. Task Manager > Processes, sorted by CPU, memory and disk in turn. Then Startup apps.
2. Reliability Monitor (`perfmon /rel`): what was installed just before it started?
3. Free space and pending restarts: `client\Get-ClientHealth.ps1`.
4. **Blue screen:** note the stop code, update BIOS and drivers from the manufacturer, and unplug docks and USB devices.
5. **Disk errors (events 7, 51, 153):** back up the user's data first, then run diagnostics and plan a replacement.
6. System files: `DISM /Online /Cleanup-Image /RestoreHealth`, then `sfc /scannow`.
7. **Memory:** `mdsched.exe` (restarts the PC).

## BitLocker and Secure Boot

**Recovery screen:** verify the user, match the **Key ID** on screen, and get the key from Entra admin center (Devices > BitLocker keys), Intune or AD. If it returns on every boot, look for a recent firmware or boot-order change.

**Before any BIOS update or firmware change**, confirm the recovery key is saved, then suspend for one restart:

```powershell
Suspend-BitLocker -MountPoint 'C:' -RebootCount 1
```

**Secure Boot certificates:** the 2011 certificates began expiring in June 2026. PCs without the 2023 ones still boot and update, but may miss future boot protection. `Get-ClientHealth.ps1` shows the status. In the System log:

| Event | Meaning | Do |
|---|---|---|
| 1808 | Done | Nothing |
| 1800 | Restart needed | Restart |
| 1801 | Incomplete | Restart, then update firmware |
| 1795 | Firmware error | Update firmware |
| 1803 | Missing key (KEK) | Ask the manufacturer for firmware support |

Don't turn Secure Boot off to clear an error.

## Printing

1. Printer on, online, no jam or error, and right default printer?
2. Can others print to it? If not, it's the printer, queue or server.
3. Clear a stuck queue. This removes every waiting job on that PC (elevated):

   ```powershell
   Stop-Service Spooler
   Remove-Item "$env:SystemRoot\System32\spool\PRINTERS\*"
   Start-Service Spooler
   ```

4. Remove and re-add the printer, with a current driver.

## Suspected compromise

Signs: MFA prompts the user didn't start, unknown inbox rules or forwarding, sent mail they didn't write, sign-ins from odd places.

1. **Tell security now.** Follow your incident process. The steps below are containment, for whoever is authorised.
2. Block sign-in, reset the password and revoke sessions:

   ```powershell
   Revoke-MgUserSignInSession -UserId jane.doe@contoso.com
   ```

3. Check for MFA methods, inbox rules, forwarding, app consents and devices the user doesn't recognise. Record them before removing them.
4. **Infected PC:** disconnect it from the network but leave it switched on. Don't wipe it until security agrees.

## Escalating

Include:

- User, device name, location, contact details and business impact
- Exact error, code, and time with time zone
- Scope: who and what is and isn't affected
- What you tried, and the result of each
- `Get-ClientHealth.ps1` output, and for sign-in failures the **Correlation ID** and **Request ID**

Remove passwords, recovery keys and tokens from screenshots and logs first.
