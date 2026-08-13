function Write-Log {
    <#
    .SYNOPSIS
        Writes a timestamped, level-tagged log line to the console and
        optionally to a file.

    .DESCRIPTION
        Shared logging helper used by scripts in this toolkit. Dot-source
        this file to make Write-Log available:

            . (Join-Path $PSScriptRoot '..\shared\Write-Log.ps1')

        Console output is colour-coded by level. If $script:LogPath is set
        (or -LogPath is passed), the same line is appended to that file.

    .PARAMETER Message
        The text to log.

    .PARAMETER Level
        One of INFO, WARN, ERROR, SUCCESS. Defaults to INFO.

    .PARAMETER LogPath
        Optional path to a log file. Falls back to $script:LogPath if set.

    .EXAMPLE
        Write-Log "Starting sync"
        Write-Log "User not found" ERROR
        Write-Log "Permission granted" SUCCESS
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Message,

        [Parameter(Position = 1)]
        [ValidateSet('INFO', 'WARN', 'ERROR', 'SUCCESS')]
        [string]$Level = 'INFO',

        [Parameter()]
        [string]$LogPath = $script:LogPath
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$timestamp] [$Level] $Message"

    $colour = switch ($Level) {
        'INFO'    { 'White' }
        'WARN'    { 'Yellow' }
        'ERROR'   { 'Red' }
        'SUCCESS' { 'Green' }
    }

    Write-Host $line -ForegroundColor $colour

    if ($LogPath) {
        try {
            $line | Out-File -FilePath $LogPath -Append -Encoding utf8
        } catch {
            Write-Host "[$timestamp] [ERROR] Could not write to log file '$LogPath': $_" -ForegroundColor Red
        }
    }
}
