# Pester 5 tests. Microsoft 365 cmdlets are stubbed, so no tenant is needed.

BeforeAll {
    $root = Split-Path $PSScriptRoot -Parent

    # Stubs so Mock has something to attach to on machines without the modules
    function global:Get-MgContext { [CmdletBinding()] param() }
    function global:Get-MgUser { [CmdletBinding()] param($UserId, $Property) }
    function global:Get-MgAuditLogSignIn { [CmdletBinding()] param($Filter, [switch]$All) }
    function global:Get-ConnectionInformation { [CmdletBinding()] param() }
    function global:Get-MailboxFolderStatistics { [CmdletBinding()] param($Identity, $FolderScope) }
    function global:Get-MailboxFolderPermission { [CmdletBinding()] param($Identity) }
    function global:Add-MailboxFolderPermission { [CmdletBinding()] param($Identity, $User, $AccessRights) }
    function global:Set-MailboxFolderPermission { [CmdletBinding()] param($Identity, $User, $AccessRights) }
    function global:Get-ADSyncScheduler { [CmdletBinding()] param() }
    function global:Start-ADSyncSyncCycle { [CmdletBinding()] param($PolicyType) }
}

AfterAll {
    'Get-MgContext', 'Get-MgUser', 'Get-MgAuditLogSignIn', 'Get-ConnectionInformation', 'Get-MailboxFolderStatistics',
    'Get-MailboxFolderPermission', 'Add-MailboxFolderPermission', 'Set-MailboxFolderPermission',
    'Get-ADSyncScheduler', 'Start-ADSyncSyncCycle' | ForEach-Object { Remove-Item "function:global:$_" -ErrorAction SilentlyContinue }
}

Describe 'Every script' {
    It '<_> has help and an example' -ForEach @(
        'client/Get-ClientHealth.ps1', 'client/Clear-TeamsCache.ps1', 'client/Repair-WindowsUpdate.ps1',
        'entra/Get-SignInTriage.ps1', 'entra/Invoke-EntraDeltaSync.ps1', 'exchange/Set-CalendarSharing.ps1'
    ) {
        $text = Get-Content (Join-Path $root $_) -Raw
        $text | Should -Match '\.SYNOPSIS'
        $text | Should -Match '\.EXAMPLE'
    }
}

Describe 'Get-ClientHealth' {
    It 'reports <Status> for <Caption> build <Build>' -ForEach @(
        @{ Caption = 'Microsoft Windows 10 Pro'; Build = '19045'; Status = 'FAIL' }
        @{ Caption = 'Microsoft Windows 11 Pro'; Build = '26100'; Status = 'FAIL' }
        @{ Caption = 'Microsoft Windows 11 Enterprise'; Build = '26100'; Status = 'OK' }
        @{ Caption = 'Microsoft Windows 11 Enterprise LTSC'; Build = '26100'; Status = 'INFO' }
        @{ Caption = 'Microsoft Windows 11 Pro'; Build = '99999'; Status = 'INFO' }
    ) {
        $os = [pscustomobject]@{ Caption = $Caption; BuildNumber = $Build; ProductType = 1; LastBootUpTime = [datetime]'2026-12-20' }
        Mock Get-CimInstance { $os }
        Mock Get-Date { [datetime]'2026-12-25' }
        $row = & "$root/client/Get-ClientHealth.ps1" -SkipNetwork | Where-Object Check -eq 'Windows version'
        $row.Status | Should -Be $Status
    }

    It 'carries on when a check cannot run' {
        Mock Get-CimInstance { throw 'WMI broken' }
        $rows = & "$root/client/Get-ClientHealth.ps1" -SkipNetwork
        ($rows | Where-Object Check -eq 'Windows version').Status | Should -Be 'UNKNOWN'
        ($rows | Where-Object Check -eq 'Pending reboot') | Should -Not -BeNullOrEmpty
    }
}

Describe 'Clear-TeamsCache' {
    BeforeEach {
        $savedLocalAppData = $env:LOCALAPPDATA
        $env:LOCALAPPDATA = Join-Path $TestDrive ([guid]::NewGuid())
        $cache = Join-Path $env:LOCALAPPDATA 'Packages/MSTeams_8wekyb3d8bbwe/LocalCache/Microsoft/MSTeams'
        $backup = Join-Path $env:LOCALAPPDATA 'backup'
        $null = New-Item -ItemType Directory "$cache/Logs", "$cache/EBWebView" -Force
        Set-Content "$cache/Logs/teams.log" 'log'
        Set-Content "$cache/EBWebView/data" 'cache'
    }
    AfterEach { $env:LOCALAPPDATA = $savedLocalAppData }

    It 'changes nothing with -WhatIf' {
        & "$root/client/Clear-TeamsCache.ps1" -LogBackupPath $backup -WhatIf
        "$cache/EBWebView/data" | Should -Exist
        $backup | Should -Not -Exist
    }

    It 'saves the logs, then empties the cache' {
        & "$root/client/Clear-TeamsCache.ps1" -LogBackupPath $backup
        "$backup/Logs/teams.log" | Should -Exist
        Get-ChildItem $cache | Should -BeNullOrEmpty
    }
}

Describe 'Get-SignInTriage' {
    BeforeEach {
        Mock Get-Module { 'installed' } -ParameterFilter { $ListAvailable }
        Mock Get-MgUser { [pscustomobject]@{ Id = 'id1'; DisplayName = 'Jane Doe'; AccountEnabled = $true } }
        Mock Get-MgAuditLogSignIn {
            foreach ($code in 0, 50126) {
                [pscustomobject]@{ CreatedDateTime = [datetime]::UtcNow; Status = [pscustomobject]@{ ErrorCode = $code; FailureReason = 'x' } }
            }
        }
    }

    It 'stops when not connected to Graph' {
        Mock Get-MgContext { }
        & "$root/entra/Get-SignInTriage.ps1" -UserPrincipalName jane.doe@contoso.com | Should -BeNullOrEmpty
        Should -Invoke Get-MgUser -Times 0
    }

    It 'returns only failures, with advice' {
        Mock Get-MgContext { 'connected' }
        $rows = @(& "$root/entra/Get-SignInTriage.ps1" -UserPrincipalName jane.doe@contoso.com)
        $rows.Count | Should -Be 1
        $rows[0].Advice | Should -Be 'Wrong username or password.'
    }
}

Describe 'Invoke-EntraDeltaSync' {
    It 'does not sync with -WhatIf' {
        Mock Start-ADSyncSyncCycle { }
        & "$root/entra/Invoke-EntraDeltaSync.ps1" -WhatIf
        Should -Invoke Start-ADSyncSyncCycle -Times 0
    }
}

Describe 'Set-CalendarSharing' {
    BeforeEach {
        Mock Get-Module { 'installed' } -ParameterFilter { $ListAvailable }
        Mock Get-MailboxFolderStatistics { [pscustomobject]@{ FolderType = 'Calendar'; Name = 'Kalender' } }
        Mock Get-MailboxFolderPermission { }
        Mock Add-MailboxFolderPermission { }
    }

    It 'stops when not connected to Exchange Online' {
        Mock Get-ConnectionInformation { }
        & "$root/exchange/Set-CalendarSharing.ps1" -Mailbox a@contoso.com -Scenario ShareWithCompany
        Should -Invoke Get-MailboxFolderStatistics -Times 0
    }

    It 'uses the real folder name on a non-English mailbox' {
        Mock Get-ConnectionInformation { 'connected' }
        & "$root/exchange/Set-CalendarSharing.ps1" -Mailbox a@contoso.com -Scenario ShareWithUser -Grantee b@contoso.com
        Should -Invoke Add-MailboxFolderPermission -Times 1 -ParameterFilter {
            $Identity -eq 'a@contoso.com:\Kalender' -and $User -eq 'b@contoso.com' -and $AccessRights -eq 'Reviewer'
        }
    }

    It 'changes nothing with -WhatIf' {
        Mock Get-ConnectionInformation { 'connected' }
        & "$root/exchange/Set-CalendarSharing.ps1" -Mailbox a@contoso.com -Scenario ShareWithCompany -WhatIf
        Should -Invoke Add-MailboxFolderPermission -Times 0
    }
}
