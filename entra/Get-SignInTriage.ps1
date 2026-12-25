<#
.SYNOPSIS
    Shows why a user can't sign in: account state plus recent failed sign-ins
    with the error code explained. Read-only.

.DESCRIPTION
    Prints the account basics (enabled, licensed, synced, last password
    change), then returns recent failed interactive sign-ins with the likely
    fix for common AADSTS codes.

    Reading sign-in logs needs a Microsoft Entra ID P1 or P2 licence in the
    tenant. New sign-ins can take a few minutes to appear.

.PARAMETER UserPrincipalName
    UPN of the affected user.

.PARAMETER Hours
    How far back to look. Default 24, maximum 720 (30 days).

.PARAMETER IncludeSuccess
    Also return successful sign-ins.

.EXAMPLE
    .\Get-SignInTriage.ps1 -UserPrincipalName jane.doe@contoso.com

.EXAMPLE
    .\Get-SignInTriage.ps1 -UserPrincipalName jane.doe@contoso.com -Hours 72 -IncludeSuccess | Format-Table

.NOTES
    Requires : Microsoft.Graph.Users + Microsoft.Graph.Reports, and
               Connect-MgGraph -Scopes 'User.Read.All','AuditLog.Read.All'
    Author   : Karl McKay-Ritchie
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$UserPrincipalName,

    [Parameter()]
    [ValidateRange(1, 720)]
    [int]$Hours = 24,

    [Parameter()]
    [switch]$IncludeSuccess
)

$sharedPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'shared\Write-Log.ps1'
if (Test-Path $sharedPath) { . $sharedPath }
else {
    function Write-Log { param($m, $l = 'INFO') Write-Host "[$l] $m" }
}

# Full list: https://learn.microsoft.com/entra/identity-platform/reference-error-codes
$advice = @{
    50034  = 'User not found in this tenant. Check the UPN and the tenant.'
    50053  = 'Smart lockout, or sign-in from a blocked IP. Check for old saved passwords on phones, then wait or reset.'
    50055  = 'Password expired. Reset it.'
    50057  = 'Account disabled. Confirm with HR or the manager before enabling.'
    50072  = 'User must register for MFA.'
    50074  = 'MFA was required and not completed.'
    50076  = 'MFA required by policy or location. Normal if a success follows.'
    50079  = 'User must register for MFA.'
    50097  = 'Device authentication required. Check join state with dsregcmd /status.'
    50105  = 'User is not assigned to this application.'
    50126  = 'Wrong username or password.'
    50173  = 'Session revoked, usually by a password change. Sign out and in again.'
    53000  = 'Conditional Access needs a compliant device. Check Intune compliance.'
    53001  = 'Conditional Access needs a joined device. Check dsregcmd /status.'
    53003  = 'Blocked by Conditional Access. Open the sign-in log entry to see which policy.'
    65001  = 'App needs consent. Send to the app or identity admin.'
    500121 = 'MFA failed, timed out or was denied. If the user did not start it, treat as a security incident.'
    700082 = 'Refresh token expired through inactivity. Sign in again.'
}

# --- Preflight ---

foreach ($module in 'Microsoft.Graph.Users', 'Microsoft.Graph.Reports') {
    if (-not (Get-Module -ListAvailable -Name $module)) {
        Write-Log "$module not installed. Run: Install-Module $module" ERROR
        return
    }
}
if (-not (Get-MgContext -ErrorAction SilentlyContinue)) {
    Write-Log "Not connected to Graph. Run: Connect-MgGraph -Scopes 'User.Read.All','AuditLog.Read.All'" ERROR
    return
}

# --- Account ---

try {
    $user = Get-MgUser -UserId $UserPrincipalName -ErrorAction Stop -Property Id, DisplayName, AccountEnabled,
        AssignedLicenses, OnPremisesSyncEnabled, OnPremisesLastSyncDateTime, LastPasswordChangeDateTime
} catch {
    Write-Log "Could not read ${UserPrincipalName}: $_" ERROR
    return
}

Write-Log "Account: $($user.DisplayName) ($UserPrincipalName)"
if ($user.AccountEnabled) { Write-Log 'Enabled: yes' } else { Write-Log 'Enabled: NO' WARN }
if ($user.AssignedLicenses) { Write-Log "Licences assigned: $(@($user.AssignedLicenses).Count)" } else { Write-Log 'Licences assigned: none' WARN }
if ($user.OnPremisesSyncEnabled) { Write-Log "Synced from AD, last sync (UTC): $($user.OnPremisesLastSyncDateTime). Also check the AD account for lockout." }
else { Write-Log 'Cloud-only account' }
Write-Log "Last password change (UTC): $($user.LastPasswordChangeDateTime)"

# --- Sign-ins ---

$since = [datetime]::UtcNow.AddHours(-$Hours).ToString('yyyy-MM-ddTHH:mm:ssZ', [cultureinfo]::InvariantCulture)
$filter = "userId eq '$($user.Id)' and createdDateTime ge $since"

try {
    $signIns = @(Get-MgAuditLogSignIn -Filter $filter -All -ErrorAction Stop)
} catch {
    Write-Log "Could not read sign-in logs (needs Entra ID P1/P2 and AuditLog.Read.All): $_" ERROR
    return
}

if (-not $IncludeSuccess) { $signIns = @($signIns | Where-Object { $_.Status.ErrorCode -ne 0 }) }
if (-not $signIns) {
    Write-Log "No matching interactive sign-ins in the last $Hours hours. The request may not be reaching Entra: check network, proxy and the account being used." WARN
    return
}

$signIns | Sort-Object CreatedDateTime -Descending | ForEach-Object {
    $code = [int]$_.Status.ErrorCode
    [pscustomobject]@{
        TimeUtc           = $_.CreatedDateTime
        App               = $_.AppDisplayName
        ErrorCode         = $code
        Reason            = if ($code -eq 0) { 'Success' } else { $_.Status.FailureReason }
        Advice            = $advice[$code]
        ConditionalAccess = $_.ConditionalAccessStatus
        ClientApp         = $_.ClientAppUsed
        IPAddress         = $_.IPAddress
        Location          = (@($_.Location.City, $_.Location.CountryOrRegion) | Where-Object { $_ }) -join ', '
        Device            = $_.DeviceDetail.DisplayName
    }
}
