# The rule of this project: a layer only uses the layers below it. This reads the code, it runs nothing.
BeforeDiscovery {
    $layers = @(
        @{ Name = 'Core';         Allowed = @() }
        @{ Name = 'Localization'; Allowed = @() }
        @{ Name = 'Data';         Allowed = @('Core', 'Localization') }
        @{ Name = 'Measurement';  Allowed = @('Core') }
        @{ Name = 'Selection';    Allowed = @('Localization') }
        @{ Name = 'Game';         Allowed = @() }
        @{ Name = 'Firewall';     Allowed = @('Core') }
        @{ Name = 'LivePing';     Allowed = @('Data', 'Measurement', 'Selection') }
        @{ Name = 'Match';        Allowed = @('Core', 'Localization', 'Data', 'Measurement') }
    )
}
BeforeAll {
    $script:src = (Resolve-Path "$PSScriptRoot\..\src").Path
    function Get-Ast([string]$Path) { [Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$null) }
    function Get-Calls([string]$Path) {
        (Get-Ast $Path).FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique
    }
    function Get-Imports([string]$Path) { [regex]::Matches([IO.File]::ReadAllText($Path), "(?m)^Import-Module .*?(\w+)\.psm1") | ForEach-Object { $_.Groups[1].Value } }
    $script:owner = @{}
    foreach ($f in Get-ChildItem "$src\*.psm1") {
        (Get-Ast $f.FullName).FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $owner[$_.Name] = $f.BaseName }
    }
}

Describe 'Layer <Name>' -ForEach $layers {
    It 'imports only the layers below it' {
        Get-Imports "$src\$Name.psm1" | Where-Object { $_ -notin $Allowed } | Should -BeNullOrEmpty
    }
    It 'calls only functions of the layers it imports' {
        $imports = @(Get-Imports "$src\$Name.psm1") + $Name
        Get-Calls "$src\$Name.psm1" | Where-Object { $owner[$_] -and $owner[$_] -notin $imports } | Should -BeNullOrEmpty
    }
}

Describe 'User interface' {
    It 'does not call the firewall, pktmon or the network by itself' {
        $files = Get-ChildItem "$src\UI" -Recurse -Include *.psm1, *.ps1
        $files.Count | Should -BeGreaterThan 5
        foreach ($f in $files) {
            Get-Calls $f.FullName | Where-Object { $_ -like '*NetFirewall*' -or $_ -in 'pktmon.exe', 'Invoke-RestMethod', 'Import-Csv', 'Export-Csv', 'Get-Process' -and $f.Name -ne 'Layout.ps1' } |
                Should -BeNullOrEmpty -Because "$($f.Name) must ask the layers below"
        }
    }
}

Describe 'Every module' {
    It 'sets its own ErrorActionPreference' {
        foreach ($f in Get-ChildItem $src -Recurse -Filter *.psm1) {
            [IO.File]::ReadAllText($f.FullName) | Should -Match "(?m)^\`$ErrorActionPreference = 'Stop'" -Because $f.Name
        }
    }
}
