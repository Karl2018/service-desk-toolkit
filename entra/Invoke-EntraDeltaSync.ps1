<#
.SYNOPSIS
    Triggers an Entra Connect delta sync, with the safety checks and
    optional verification that make it useful on a live ticket.

.DESCRIPTION
    Wraps Start-ADSyncSyncCycle -PolicyType Delta with the checks you
    actually want when working a "why hasn't my account synced yet" ticket:

      - Confirms the ADSync module is present
      - Waits if a sync cycle is already in progress (up to -TimeoutSeconds)
      - Triggers the delta sync
      - Optionally polls Microsoft Graph to verify a specific user's cloud
        object has updated since the sync ran

    Runs on the Entra Connect server directly, or against a remote Entra
    Connect server via -ComputerName (WinRM required).

.PARAMETER ComputerName
    The Entra Connect server. Omit to run locally.

.PARAMETER VerifyUser
    Optional UPN. After the sync, polls Microsoft Graph and reports whether
    the user's cloud account exists and when it last synced. Requires the
    Microsoft.Graph.Users module and an active Connect-MgGraph session on the
    machine running this script.

.PARAMETER TimeoutSeconds
    How long to wait for an in-progress sync to finish, and how long to poll
    for verification. Default 120.

.EXAMPLE
    Invoke-EntraDeltaSync -ComputerName ADSYNC01

.EXAMPLE
    Invoke-EntraDeltaSync -ComputerName ADSYNC01 -VerifyUser jane.doe@contoso.com

.EXAMPLE
    Invoke-EntraDeltaSync -WhatIf

.NOTES
    Requires : ADSync module on the target machine (comes with Entra Connect)
               Microsoft.Graph.Users + Connect-MgGraph for -VerifyUser
    Author   : Karl McKay-Ritchie
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
param(
    [Parameter()]
    [string]$ComputerName,

    [Parameter()]
    [string]$VerifyUser,

    [Parameter()]
    [ValidateRange(10, 600)]
    [int]$TimeoutSeconds = 120
)

# --- Load shared helpers ---

$sharedPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'shared\Write-Log.ps1'
if (Test-Path $sharedPath) { . $sharedPath }
else {
    function Write-Log { param($m, $l = 'INFO') Write-Host "[$l] $m" }
}

# --- The sync body (used locally and remotely) ---

$syncScript = {
    param([int]$Timeout)

    if (-not (Get-Module -ListAvailable -Name ADSync)) {
        throw "ADSync module not found on $env:COMPUTERNAME. Is this the Entra Connect server?"
    }
    Import-Module ADSync -ErrorAction Stop

    $waited = 0
    while ((Get-ADSyncScheduler).SyncCycleInProgress -and $waited -lt $Timeout) {
        Start-Sleep -Seconds 5
        $waited += 5
    }
    if ((Get-ADSyncScheduler).SyncCycleInProgress) {
        throw "A sync cycle was still in progress after $Timeout seconds."
    }

    $result = Start-ADSyncSyncCycle -PolicyType Delta
    "Delta sync triggered on $env:COMPUTERNAME. Result: $($result.Result)"
}

$action = if ($ComputerName) { "Trigger delta sync on $ComputerName" } else { "Trigger delta sync locally" }
if (-not $PSCmdlet.ShouldProcess($action)) { return }

# --- Run it ---

try {
    if ($ComputerName) {
        Write-Log "Connecting to $ComputerName via WinRM..."
        $result = Invoke-Command -ComputerName $ComputerName -ScriptBlock $syncScript -ArgumentList $TimeoutSeconds -ErrorAction Stop
    } else {
        $result = & $syncScript $TimeoutSeconds
    }
    Write-Log $result SUCCESS
} catch {
    Write-Log "Sync failed: $_" ERROR
    return
}

# --- Optional Graph verification ---

if (-not $VerifyUser) { return }

if (-not (Get-Module -ListAvailable -Name Microsoft.Graph.Users)) {
    Write-Log "Microsoft.Graph.Users module not installed - skipping verification." WARN
    return
}

# Get-MgContext returns nothing (it does not throw) when there is no session
if (-not (Get-MgContext -ErrorAction SilentlyContinue)) {
    Write-Log "Not connected to Graph. Run: Connect-MgGraph -Scopes 'User.Read.All'" WARN
    return
}

Write-Log "Polling Graph for $VerifyUser (up to $TimeoutSeconds s)..."
$elapsed  = 0
$interval = 10
$syncTriggeredAt = [datetime]::UtcNow.AddSeconds(-30)  # Graph returns UTC; give a little slack

while ($elapsed -lt $TimeoutSeconds) {
    Start-Sleep -Seconds $interval
    $elapsed += $interval

    try {
        $user = Get-MgUser -UserId $VerifyUser -Property OnPremisesLastSyncDateTime, DisplayName -ErrorAction Stop
        if ($user.OnPremisesLastSyncDateTime -and $user.OnPremisesLastSyncDateTime -gt $syncTriggeredAt) {
            Write-Log "Verified: $($user.DisplayName) last synced at $($user.OnPremisesLastSyncDateTime)." SUCCESS
            return
        }
    } catch {
        # User might not yet exist in Entra ID - keep polling until timeout
        Write-Verbose "Not found yet: $_"
    }
}

if ($user) {
    Write-Log "User exists but last sync ($($user.OnPremisesLastSyncDateTime)) hasn't updated within the window." WARN
} else {
    Write-Log "User not found in Entra ID after $TimeoutSeconds s. Sync may still be processing, or the account isn't in scope." WARN
}
