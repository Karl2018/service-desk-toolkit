<#
.SYNOPSIS
    Repairs the Windows component store and resets the Windows Update cache.

.DESCRIPTION
    For a PC where updates repeatedly fail to download or install:

      1. DISM /RestoreHealth, then sfc /scannow
      2. Stops the update services
      3. Renames SoftwareDistribution and catroot2 (nothing is deleted)
      4. Restarts the services that were running

    Check docs/troubleshooting.md first. Some update errors are known issues
    that Microsoft repairs automatically, and this will not help with those.

    The renamed folders can be deleted once updates install again.

.PARAMETER SkipImageRepair
    Skip DISM and SFC and only reset the update cache.

.EXAMPLE
    .\Repair-WindowsUpdate.ps1 -WhatIf

.EXAMPLE
    .\Repair-WindowsUpdate.ps1 -SkipImageRepair

.NOTES
    Requires : Elevated Windows PowerShell 5.1 or PowerShell 7+
    Author   : Karl McKay-Ritchie
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter()]
    [switch]$SkipImageRepair
)

$sharedPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'shared\Write-Log.ps1'
if (Test-Path $sharedPath) { . $sharedPath }
else {
    function Write-Log { param($m, $l = 'INFO') Write-Host "[$l] $m" }
}

# --- Preflight ---

if (-not $WhatIfPreference) {
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Log 'Run this from an elevated PowerShell window.' ERROR
        return
    }
}

if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
    Write-Log 'A restart is already pending. Restart and retry the update before running this.' ERROR
    return
}

# --- Component store and system files ---

if (-not $SkipImageRepair -and $PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Run DISM /RestoreHealth and sfc /scannow')) {
    Write-Log 'Running DISM /RestoreHealth. This can take 20 minutes or more...'
    & dism.exe /Online /Cleanup-Image /RestoreHealth | Out-Host
    if ($LASTEXITCODE -eq 0) { Write-Log 'DISM completed.' SUCCESS }
    elseif ($LASTEXITCODE -eq 3010) { Write-Log 'DISM completed. Restart required.' WARN }
    else { Write-Log "DISM failed with exit code $LASTEXITCODE. See C:\Windows\Logs\DISM\dism.log" WARN }

    Write-Log 'Running sfc /scannow...'
    & sfc.exe /scannow | Out-Host
    Write-Log "SFC finished with exit code $LASTEXITCODE. Its summary is above; details in C:\Windows\Logs\CBS\CBS.log"
}

# --- Update cache ---

if (-not $PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Stop update services and rename SoftwareDistribution and catroot2')) { return }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$services = 'wuauserv', 'bits', 'cryptsvc'
$wasRunning = @(Get-Service -Name $services -ErrorAction SilentlyContinue | Where-Object Status -eq 'Running' | ForEach-Object Name)

try {
    foreach ($service in $services) {
        Write-Log "Stopping $service..."
        Stop-Service -Name $service -Force -ErrorAction Stop
    }
    foreach ($folder in "$env:SystemRoot\SoftwareDistribution", "$env:SystemRoot\System32\catroot2") {
        if (Test-Path -LiteralPath $folder) {
            $newName = "$(Split-Path $folder -Leaf).$stamp.old"
            Rename-Item -LiteralPath $folder -NewName $newName -ErrorAction Stop
            Write-Log "Renamed $folder to $newName"
        }
    }
    Write-Log 'Update cache reset. Restart, then check for updates.' SUCCESS
} catch {
    Write-Log "Reset did not finish: $_" ERROR
} finally {
    foreach ($service in $wasRunning) {
        try { Start-Service -Name $service -ErrorAction Stop }
        catch { Write-Log "Could not restart ${service}: $_" ERROR }
    }
}
