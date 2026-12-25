<#
.SYNOPSIS
    Clears the new Teams client cache for the current user, keeping the logs.

.DESCRIPTION
    Closes Teams, copies its Logs folder somewhere safe, then deletes the
    contents of the new Teams cache folder.

    Use it for local client faults such as a blank window or a stuck client.
    Microsoft advises against it for missing messages, chat history, missing
    channels or wrong unread counts: it does not fix those, and it destroys
    the logs needed to find the cause.

    Run as the affected user. Does not touch classic Teams or Teams Rooms.

.PARAMETER LogBackupPath
    Folder to copy the Teams logs into. Default: a timestamped folder in the
    user's temp directory.

.EXAMPLE
    .\Clear-TeamsCache.ps1 -WhatIf

.EXAMPLE
    .\Clear-TeamsCache.ps1 -LogBackupPath C:\Temp\INC12345

.NOTES
    Requires : Windows PowerShell 5.1 or PowerShell 7+
    Author   : Karl McKay-Ritchie
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$LogBackupPath = (Join-Path ([IO.Path]::GetTempPath()) "TeamsLogs-$(Get-Date -Format 'yyyyMMdd-HHmmss')")
)

$sharedPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'shared\Write-Log.ps1'
if (Test-Path $sharedPath) { . $sharedPath }
else {
    function Write-Log { param($m, $l = 'INFO') Write-Host "[$l] $m" }
}

if (-not $env:LOCALAPPDATA) {
    Write-Log 'LOCALAPPDATA is not set. Run this in the affected user''s Windows session.' ERROR
    return
}

$cachePath = Join-Path $env:LOCALAPPDATA 'Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams'
if (-not (Test-Path -LiteralPath $cachePath)) {
    Write-Log "New Teams cache not found at $cachePath. Is new Teams installed for this user?" WARN
    return
}

if (-not $PSCmdlet.ShouldProcess($cachePath, 'Close Teams, back up logs and delete cache contents')) { return }

try {
    # Only this session, so other users on a shared or RDS host keep their Teams
    $sessionId = (Get-Process -Id $PID).SessionId
    $teams = @(Get-Process -Name 'ms-teams' -ErrorAction SilentlyContinue | Where-Object SessionId -eq $sessionId)
    if ($teams) {
        Write-Log 'Closing Teams...'
        $teams | Stop-Process -Force -ErrorAction SilentlyContinue
        $teams | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue
    }

    $logs = Join-Path $cachePath 'Logs'
    if (Test-Path -LiteralPath $logs) {
        $null = New-Item -ItemType Directory -Path $LogBackupPath -Force -ErrorAction Stop
        Copy-Item -LiteralPath $logs -Destination $LogBackupPath -Recurse -Force -ErrorAction Stop
        Write-Log "Logs saved to $LogBackupPath"
    }

    Get-ChildItem -LiteralPath $cachePath -Force -ErrorAction Stop | Remove-Item -Recurse -Force -ErrorAction Stop
    Write-Log 'Teams cache cleared. The next start will be slower than usual.' SUCCESS
} catch {
    Write-Log "Failed to clear the Teams cache: $_" ERROR
}
