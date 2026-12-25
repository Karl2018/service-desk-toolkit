@{
    ExcludeRules = @(
        'PSAvoidUsingWriteHost'              # Write-Log is deliberately console output for the engineer
        'PSAvoidOverwritingBuiltInCmdlets'   # Write-Log is not a built-in in 5.1 or 7
        'PSAvoidUsingPositionalParameters'   # Short internal helpers read better without names
    )
    Rules = @{
        PSUseCompatibleSyntax = @{ Enable = $true; TargetVersions = @('5.1', '7.0') }
    }
}
