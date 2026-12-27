# Microsoft changes that cause tickets

Checked **25 December 2027**. Microsoft moves these dates often, so confirm on the linked page before acting.

| Change | Date | What users see | Do |
|---|---|---|---|
| **SMTP AUTH with a password** switched off by default | Gradual rollout from late January 2027 | Scanners, printers and apps stop sending | Find affected accounts in the SMTP AUTH Clients Submission report, then move to OAuth or a relay connector. Exemptions (up to 50 mailboxes) last until 31 March 2027. [Reminder](https://techcommunity.microsoft.com/blog/exchange/reminder-smtp-auth-basic-authentication-will-be-disabled-by-default-soon/4583078) |
| **Exchange Web Services** switched off in Exchange Online | Phased from October 2026, fully off April 2027 | Older mail, calendar and room-booking apps fail | Ask the vendor for a Microsoft Graph version. [Details](https://learn.microsoft.com/exchange/clients-and-mobile-in-exchange-online/deprecation-of-ews-exchange-online) |
| **Entra Connect Sync** needs 2.6.84.0 or later, plus application-based authentication | 7 April 2027 | All directory sync stops | Upgrade to the latest version. 2.6.92.0 was current in September 2026 and fixes faults in 2.6.84.0 and 2.6.91.0. [Version history](https://learn.microsoft.com/entra/identity/hybrid/connect/reference-connect-version-history) |
| **`Connect-ExchangeOnline -Credential`** removed | Module versions released from December 2026 | Unattended scripts fail after a module update | Interactive sign-in, or certificate or managed identity for automation. [Announcement](https://techcommunity.microsoft.com/blog/exchange/deprecation-of-the-credential-parameter-in-exchange-online-powershell/4494584) |
| **Secure Boot 2011 certificates** expire | From June 2026 | Usually nothing; sometimes BitLocker recovery | Firmware first, then the certificate update. [Guide](https://learn.microsoft.com/troubleshoot/windows-client/windows-security/update-secure-boot-certificates) |
| **SaRA command line** removed from Windows | 10 March 2026 | Old scripts fail | Use `GetHelpCmd.exe`. [Overview](https://learn.microsoft.com/troubleshoot/microsoft-365/admin/miscellaneous/get-help-command-line-overview) |
| **Classic Outlook** support extended, and the automatic switch planned for March 2027 cancelled | Supported to at least 2035 | "Do I have to move to new Outlook?" | No forced date; admins control it. [MC1594989](https://mc.merill.net/message/MC1594989) |

## Windows end of updates

| Version | Home and Pro | Enterprise and Education |
|---|---|---|
| Windows 10 22H2 | **Ended** 14 Oct 2025 | **Ended** 14 Oct 2025 |
| Windows 11 23H2 | **Ended** 11 Nov 2025 | **Ended** 10 Nov 2026 |
| Windows 11 24H2 | **Ended** 13 Oct 2026 | 12 Oct 2027 |
| Windows 11 25H2 | 12 Oct 2027 | 10 Oct 2028 |

Windows 10 PCs enrolled in Extended Security Updates, and LTSC editions, have different dates. For those and newer versions, see [supported versions](https://learn.microsoft.com/windows/release-health/supported-versions-windows-client).

The same dates are in the `$endDates` table in `client/Get-ClientHealth.ps1`. Update both together.

## Quick checks

```powershell
# Exchange Online: tenant settings for EWS and SMTP AUTH (read-only)
Get-OrganizationConfig | Format-List EwsEnabled
Get-TransportConfig    | Format-List SmtpClientAuthenticationDisabled

# On the Entra Connect server: installed version
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' |
    Where-Object DisplayName -like 'Microsoft*Connect*' | Select-Object DisplayName, DisplayVersion
```
