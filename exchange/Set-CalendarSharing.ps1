<#
.SYNOPSIS
    Sets calendar sharing permissions on a user's mailbox in Exchange Online.

.DESCRIPTION
    Wraps Set-MailboxFolderPermission / Add-MailboxFolderPermission /
    Remove-MailboxFolderPermission to make common calendar-sharing tickets a
    one-command operation.

    Handles the things that normally trip up ad-hoc one-liners:
      - Auto-detects the Calendar folder name so it works on non-English
        mailboxes (Kalender, Calendrier, Calendario, ...)
      - Detects whether a permission entry already exists and uses Add- vs
        Set- accordingly (a common ticket failure mode)
      - Common scenarios exposed as a single -Scenario parameter
      - Prints a before/after permission table for easy ticket screenshotting
      - Full -WhatIf support before you touch anything

.PARAMETER Mailbox
    UPN of the mailbox whose calendar you're modifying.

.PARAMETER Scenario
    The sharing action to apply.
      - ShareWithCompany : grants everyone in the tenant the AccessRights level
                          (default: Reviewer) on the mailbox calendar.
      - ShareWithUser    : grants -Grantee the AccessRights level (default:
                          Reviewer) on the mailbox calendar.
      - RemoveUser       : removes -Grantee's permission entry entirely.
      - MakeFreeBusy     : sets Default to AvailabilityOnly (colleagues only
                          see free/busy blocks, no subject or body).

.PARAMETER Grantee
    Required when Scenario is ShareWithUser or RemoveUser. UPN of the user to
    grant or revoke permission for.

.PARAMETER AccessRights
    Optional. Overrides the default access level. Must be a valid Exchange
    calendar role.

.EXAMPLE
    Set-CalendarSharing -Mailbox jane.doe@contoso.com -Scenario ShareWithCompany

.EXAMPLE
    Set-CalendarSharing -Mailbox jane.doe@contoso.com -Scenario ShareWithUser -Grantee john.smith@contoso.com

.EXAMPLE
    Set-CalendarSharing -Mailbox jane.doe@contoso.com -Scenario ShareWithUser -Grantee john.smith@contoso.com -AccessRights Editor -WhatIf

.EXAMPLE
    Set-CalendarSharing -Mailbox jane.doe@contoso.com -Scenario RemoveUser -Grantee john.smith@contoso.com

.NOTES
    Requires : ExchangeOnlineManagement module + Connect-ExchangeOnline session
    Author   : Karl McKay-Ritchie
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Mailbox,

    [Parameter(Mandatory)]
    [ValidateSet('ShareWithCompany', 'ShareWithUser', 'RemoveUser', 'MakeFreeBusy')]
    [string]$Scenario,

    [Parameter()]
    [string]$Grantee,

    [Parameter()]
    [ValidateSet('Owner', 'PublishingEditor', 'Editor', 'PublishingAuthor',
                 'Author', 'NonEditingAuthor', 'Reviewer', 'Contributor',
                 'AvailabilityOnly', 'LimitedDetails')]
    [string]$AccessRights
)

# --- Load shared helpers ---

$sharedPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'shared\Write-Log.ps1'
if (Test-Path $sharedPath) { . $sharedPath }
else {
    function Write-Log { param($m, $l = 'INFO') Write-Host "[$l] $m" }
}

# --- Preflight ---

if (-not (Get-Module -ListAvailable -Name ExchangeOnlineManagement)) {
    Write-Log "ExchangeOnlineManagement module not installed. Run: Install-Module ExchangeOnlineManagement" ERROR
    return
}

# Get-ConnectionInformation returns nothing (it does not throw) when there is no session
if (-not (Get-ConnectionInformation -ErrorAction SilentlyContinue)) {
    Write-Log "Not connected to Exchange Online. Run: Connect-ExchangeOnline" ERROR
    return
}

if ($Scenario -in 'ShareWithUser', 'RemoveUser' -and -not $Grantee) {
    Write-Log "-Grantee is required for scenario '$Scenario'." ERROR
    return
}

# --- Locate the calendar folder (handles non-English mailboxes) ---

Write-Log "Locating calendar folder for $Mailbox..."
try {
    $calendarFolder = Get-MailboxFolderStatistics -Identity $Mailbox -FolderScope Calendar -ErrorAction Stop |
        Where-Object { $_.FolderType -eq 'Calendar' } |
        Select-Object -First 1

    if (-not $calendarFolder) {
        Write-Log "No calendar folder found for $Mailbox." ERROR
        return
    }

    $folderPath = "$($Mailbox):\$($calendarFolder.Name)"
    Write-Log "Using folder path: $folderPath"
} catch {
    Write-Log "Failed to locate calendar folder: $_" ERROR
    return
}

# --- Resolve target identity + rights per scenario ---

switch ($Scenario) {
    'ShareWithCompany' {
        $targetIdentity = 'Default'
        $rights = if ($AccessRights) { $AccessRights } else { 'Reviewer' }
    }
    'ShareWithUser' {
        $targetIdentity = $Grantee
        $rights = if ($AccessRights) { $AccessRights } else { 'Reviewer' }
    }
    'RemoveUser' {
        $targetIdentity = $Grantee
        $rights = $null
    }
    'MakeFreeBusy' {
        $targetIdentity = 'Default'
        $rights = 'AvailabilityOnly'
    }
}

# --- Snapshot BEFORE ---

Write-Log "Current permissions:"
$before = Get-MailboxFolderPermission -Identity $folderPath -ErrorAction SilentlyContinue
$before | Format-Table User, AccessRights -AutoSize | Out-String | Write-Host

# --- Apply change ---

$action = if ($Scenario -eq 'RemoveUser') {
    "Remove '$targetIdentity' from calendar permissions on $Mailbox"
} else {
    "Set '$targetIdentity' to '$rights' on $Mailbox calendar"
}

if ($PSCmdlet.ShouldProcess($Mailbox, $action)) {
    try {
        if ($Scenario -eq 'RemoveUser') {
            Remove-MailboxFolderPermission -Identity $folderPath -User $targetIdentity -Confirm:$false -ErrorAction Stop
            Write-Log "Removed $targetIdentity from $folderPath" SUCCESS
        }
        else {
            $existing = $before | Where-Object {
                $_.User.DisplayName -eq $targetIdentity -or
                $_.User.ToString()   -eq $targetIdentity -or
                $_.User.RecipientPrincipal.PrimarySmtpAddress -eq $targetIdentity
            }

            if ($existing) {
                Write-Log "Existing entry found — using Set-MailboxFolderPermission"
                Set-MailboxFolderPermission -Identity $folderPath -User $targetIdentity -AccessRights $rights -ErrorAction Stop
            } else {
                Write-Log "No existing entry — using Add-MailboxFolderPermission"
                Add-MailboxFolderPermission -Identity $folderPath -User $targetIdentity -AccessRights $rights -ErrorAction Stop
            }
            Write-Log "Set $targetIdentity to $rights on $folderPath" SUCCESS
        }

        # --- Snapshot AFTER ---
        Write-Log "New permissions:"
        Get-MailboxFolderPermission -Identity $folderPath |
            Format-Table User, AccessRights -AutoSize | Out-String | Write-Host

    } catch {
        Write-Log "Failed to apply change: $_" ERROR
    }
}
