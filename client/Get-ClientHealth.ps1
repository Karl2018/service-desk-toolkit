<#
.SYNOPSIS
    First-look health check for a Windows PC. Read-only.

.DESCRIPTION
    Runs the checks worth doing before anything else on a "my PC is slow /
    can't sign in / won't update" ticket and returns one row per check:

      - Windows version and whether it is still supported
      - Uptime and pending reboot
      - Free space on the system drive
      - Problem devices in Device Manager
      - DNS and TCP 443 to the main Microsoft 365 endpoints
      - Entra join state, device health and Primary Refresh Token (dsregcmd)
      - Secure Boot 2023 certificate status
      - Unexpected shutdowns, bugchecks and disk errors in the last 7 days

    Changes nothing. A check that cannot run reports UNKNOWN and the rest
    carry on. Works in Windows PowerShell 5.1, so nothing to install.

    Run it as the affected user, not elevated: the Primary Refresh Token
    belongs to whoever runs the command.

.PARAMETER SkipNetwork
    Skip the DNS and connectivity checks.

.EXAMPLE
    .\Get-ClientHealth.ps1 | Format-Table -Wrap

.EXAMPLE
    .\Get-ClientHealth.ps1 | Where-Object Status -ne 'OK' | Format-List

.EXAMPLE
    .\Get-ClientHealth.ps1 | Export-Csv .\health.csv -NoTypeInformation

.NOTES
    Requires : Windows PowerShell 5.1 or PowerShell 7+
    Author   : Karl McKay-Ritchie
#>
[CmdletBinding()]
param(
    [Parameter()]
    [switch]$SkipNetwork
)

function Format-Result {
    param([string]$Check, [string]$Status, [string]$Detail, [string]$NextStep = '')
    [pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail; NextStep = $NextStep }
}

function Invoke-Check {
    param([string]$Name, [scriptblock]$Script)
    try { & $Script }
    catch { Format-Result $Name 'UNKNOWN' "Check could not run: $($_.Exception.Message)" }
}

# --- Windows version ---

Invoke-Check 'Windows version' {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $build = [int]$os.BuildNumber
    $label = "$($os.Caption) build $build"

    # End-of-updates dates: learn.microsoft.com/windows/release-health/supported-versions-windows-client
    $endDates = @{
        19045 = @{ Pro = '2025-10-14'; Enterprise = '2025-10-14' }   # Windows 10 22H2 (ESU excepted)
        22631 = @{ Pro = '2025-11-11'; Enterprise = '2026-11-10' }   # 23H2
        26100 = @{ Pro = '2026-10-13'; Enterprise = '2027-10-12' }   # 24H2
        26200 = @{ Pro = '2027-10-12'; Enterprise = '2028-10-10' }   # 25H2
    }

    # Servers and LTSC share build numbers with client releases but have their own lifecycles
    if ($os.ProductType -ne 1 -or $os.Caption -match 'LTSC' -or -not $endDates.ContainsKey($build)) {
        Format-Result 'Windows version' 'INFO' $label 'Check the end date on the Windows release health page.'
        return
    }

    $edition = if ($os.Caption -match 'Enterprise|Education') { 'Enterprise' } else { 'Pro' }
    $end = [datetime]::ParseExact($endDates[$build][$edition], 'yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $endText = $end.ToString('yyyy-MM-dd')

    if ((Get-Date).Date -gt $end) {
        Format-Result 'Windows version' 'FAIL' "$label - updates ended $endText" 'Upgrade to a supported version (or confirm ESU enrolment on Windows 10).'
    } elseif ((Get-Date).Date -gt $end.AddDays(-90)) {
        Format-Result 'Windows version' 'WARN' "$label - updates end $endText" 'Plan the feature update.'
    } else {
        Format-Result 'Windows version' 'OK' "$label - updates until $endText"
    }
}

# --- Uptime ---

Invoke-Check 'Uptime' {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $days = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalDays, 1)
    if ($days -gt 7) {
        Format-Result 'Uptime' 'WARN' "$days days since last boot" 'Use Restart. Shut down does not reset uptime when Fast Startup is on.'
    } else {
        Format-Result 'Uptime' 'OK' "$days days since last boot"
    }
}

# --- Pending reboot ---

Invoke-Check 'Pending reboot' {
    $reasons = @()
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $reasons += 'component servicing' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $reasons += 'Windows Update' }
    $sm = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction SilentlyContinue
    if ($sm.PendingFileRenameOperations) { $reasons += 'pending file renames' }

    if ($reasons) { Format-Result 'Pending reboot' 'WARN' ($reasons -join ', ') 'Restart before troubleshooting further.' }
    else { Format-Result 'Pending reboot' 'OK' 'None' }
}

# --- Disk space ---

Invoke-Check 'System drive space' {
    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
    if (-not $disk) { throw "Drive $env:SystemDrive not found." }
    $free = [math]::Round($disk.FreeSpace / 1GB, 1)
    $detail = "$free GB free of $([math]::Round($disk.Size / 1GB)) GB"
    if     ($free -lt 5)  { Format-Result 'System drive space' 'FAIL' $detail 'Free space now: Settings > System > Storage > Cleanup recommendations.' }
    elseif ($free -lt 20) { Format-Result 'System drive space' 'WARN' $detail 'Feature updates may fail. Run Cleanup recommendations.' }
    else                  { Format-Result 'System drive space' 'OK' $detail }
}

# --- Problem devices ---

Invoke-Check 'Devices' {
    # Code 22 = disabled on purpose, 45 = not currently connected
    $bad = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction Stop |
        Where-Object { $_.ConfigManagerErrorCode -notin 22, 45 })
    if ($bad) {
        $names = ($bad | ForEach-Object { "$($_.Name) (code $($_.ConfigManagerErrorCode))" }) -join '; '
        Format-Result 'Devices' 'WARN' $names 'Install the driver from the PC manufacturer.'
    } else { Format-Result 'Devices' 'OK' 'No device errors' }
}

# --- Network ---

if (-not $SkipNetwork) {
    foreach ($endpoint in 'login.microsoftonline.com', 'enterpriseregistration.windows.net', 'outlook.office365.com', 'teams.microsoft.com') {
        Invoke-Check "Network: $endpoint" {
            try { $null = [System.Net.Dns]::GetHostAddresses($endpoint) }
            catch {
                Format-Result "Network: $endpoint" 'FAIL' 'DNS lookup failed' 'Check DNS servers and VPN, then ipconfig /flushdns.'
                return
            }
            $client = New-Object System.Net.Sockets.TcpClient
            try {
                $connected = $false
                try { $connected = $client.ConnectAsync($endpoint, 443).Wait(5000) } catch { $connected = $false }
                if ($connected) { Format-Result "Network: $endpoint" 'OK' 'DNS and TCP 443 good' }
                else { Format-Result "Network: $endpoint" 'WARN' 'DNS good, no direct TCP 443' 'Expected behind an explicit proxy. Otherwise check firewall or VPN.' }
            } finally { $client.Dispose() }
        }
    }
}

# --- Entra device state ---

Invoke-Check 'Entra device' {
    $raw = & dsregcmd.exe /status
    $state = @{}
    foreach ($line in $raw) {
        if ($line -match '^\s*(\w[\w ]*?)\s*:\s*(.+?)\s*$' -and -not $state.ContainsKey($Matches[1])) { $state[$Matches[1]] = $Matches[2] }
    }
    if (-not $state.ContainsKey('AzureAdJoined')) { throw 'Could not read dsregcmd output.' }

    $join = if ($state.AzureAdJoined -eq 'YES' -and $state.DomainJoined -eq 'YES') { 'Entra hybrid joined' }
            elseif ($state.AzureAdJoined -eq 'YES') { 'Entra joined' }
            elseif ($state.DomainJoined -eq 'YES') { 'AD domain joined only' }
            elseif ($state.WorkplaceJoined -eq 'YES') { 'Entra registered' }
            else { 'Not joined' }
    Format-Result 'Entra join' 'INFO' $join

    if ($state.AzureAdJoined -ne 'YES') { return }

    if ($state.DeviceAuthStatus) {
        if ($state.DeviceAuthStatus -eq 'SUCCESS') { Format-Result 'Entra device health' 'OK' 'SUCCESS' }
        else { Format-Result 'Entra device health' 'FAIL' $state.DeviceAuthStatus 'Check the device exists and is enabled in Entra. See docs/troubleshooting.md, Sign-in.' }
    }

    if ($state.AzureAdPrt -eq 'YES') {
        Format-Result 'Primary Refresh Token' 'OK' "Updated $($state.AzureAdPrtUpdateTime)"
    } else {
        $detail = 'No PRT for the user running this script'
        if ($state.ContainsKey('Attempt Status')) { $detail += " (attempt status $($state['Attempt Status']))" }
        Format-Result 'Primary Refresh Token' 'FAIL' $detail 'Confirm this ran as the affected user, then lock and unlock with internet access and re-check.'
    }
}

# --- Secure Boot 2023 certificates ---

Invoke-Check 'Secure Boot certificates' {
    $base = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot'
    $enabled = (Get-ItemProperty "$base\State" -ErrorAction SilentlyContinue).UEFISecureBootEnabled
    if ($enabled -ne 1) {
        Format-Result 'Secure Boot certificates' 'WARN' 'Secure Boot is off or not supported' 'Suspend BitLocker before changing firmware settings.'
        return
    }

    # Microsoft's articles differ on which of these two keys holds the value, so read both
    $servicing = Get-ItemProperty "$base\Servicing" -ErrorAction SilentlyContinue
    $status = $servicing.UEFICA2023Status
    if (-not $status) { $status = (Get-ItemProperty $base -ErrorAction SilentlyContinue).UEFICA2023Status }
    $fault = $servicing.UEFICA2023Error

    if ($fault) { Format-Result 'Secure Boot certificates' 'FAIL' "Status '$status', error $fault" 'Update the BIOS/UEFI, then check System log events 1795, 1801 and 1803.' }
    elseif ($status -eq 'Updated') { Format-Result 'Secure Boot certificates' 'OK' '2023 certificates applied' }
    else {
        if (-not $status) { $status = 'not reported' }
        Format-Result 'Secure Boot certificates' 'WARN' "2023 certificates: $status" 'Install OEM firmware and Windows updates, restart, re-check.'
    }
}

# --- Recent crashes and disk errors ---

Invoke-Check 'Stability (7 days)' {
    $since = (Get-Date).AddDays(-7)
    $queries = @(
        @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $since }
        @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; StartTime = $since }
        @{ LogName = 'System'; ProviderName = 'disk'; Id = 7, 51, 153; StartTime = $since }
    )
    $events = foreach ($query in $queries) {
        # "Nothing found" and "provider not registered" are both good news; anything else is a real failure
        try { Get-WinEvent -FilterHashtable $query -ErrorAction Stop }
        catch { if ($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound|NoMatchingProvidersFound') { throw } }
    }
    if ($events) {
        $summary = ($events | Group-Object ProviderName, Id | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join '; '
        Format-Result 'Stability (7 days)' 'WARN' $summary 'See docs/troubleshooting.md, Crashes and slow PCs.'
    } else { Format-Result 'Stability (7 days)' 'OK' 'No crashes or disk errors logged' }
}
