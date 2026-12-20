BeforeAll {
    Import-Module "$PSScriptRoot\..\src\Selection.psm1" -Force

    function New-Row([string]$Region, $Ping, [switch]$Zone, [string]$Provider = 'Amazon') {
        [pscustomobject]@{ Provider = $Provider; Region = $Region; Location = ''; Ping = $Ping; Jitter = 0; IsZone = [bool]$Zone; Decision = ''; Blocked = $false }
    }
    function Get-Keys($Rows, [int]$Limit, [int]$Max, [int]$Min) { (@(Get-AutoSelection $Rows $Limit $Max $Min) | ForEach-Object { $_ } | Sort-Object) -join ' ' }

    $script:rows = @(
        (New-Row 'sao-paulo' 82), (New-Row 'santiago' 32 -Provider 'Google'), (New-Row 'virginia' 94), (New-Row 'santiago-aws' 41), (New-Row 'silent' $null)
        (New-Row 'lima-zone' 1 -Zone), (New-Row 'miami-zone' 66 -Zone), (New-Row 'atlanta-zone' 90 -Zone), (New-Row 'silent-zone' $null -Zone)
    )
}

Describe 'Get-AutoSelection' {
    It 'keeps the closest regions up to the maximum number' {
        Get-Keys $rows 100 2 1 | Should -Be 'Amazon/lima-zone Amazon/santiago-aws Google/santiago'
    }
    It 'keeps everything under the limit when there is no maximum (0)' {
        Get-Keys $rows 100 0 1 | Should -Be 'Amazon/atlanta-zone Amazon/lima-zone Amazon/miami-zone Amazon/santiago-aws Amazon/sao-paulo Amazon/virginia Google/santiago'
    }
    It 'keeps the minimum number of regions even when they are over the limit' {
        Get-Keys $rows 10 4 2 | Should -Be 'Amazon/lima-zone Amazon/santiago-aws Google/santiago'
    }
    It 'does not let Local Zones use up the maximum' {
        $keys = Get-AutoSelection $rows 100 3 1
        $keys.Contains('Amazon/lima-zone') | Should -BeTrue
        @($rows | Where-Object { -not $_.IsZone -and $keys.Contains((Get-ServerKey $_)) }).Count | Should -Be 3
    }
    It 'drops a Local Zone that is farther than the farthest region kept' {
        $keys = Get-AutoSelection $rows 100 3 1      # farthest region kept: sao-paulo, 82 ms
        $keys.Contains('Amazon/miami-zone') | Should -BeTrue
        $keys.Contains('Amazon/atlanta-zone') | Should -BeFalse
    }
    It 'never selects a server without data' {
        $keys = Get-AutoSelection $rows 500 0 9
        $keys.Contains('Amazon/silent') | Should -BeFalse
        $keys.Contains('Amazon/silent-zone') | Should -BeFalse
    }
    It 'returns an empty set, not nothing, when nothing was measured' {
        $keys = Get-AutoSelection @((New-Row 'silent' $null)) 100 4 2
        $keys.GetType().Name | Should -Be 'HashSet`1'
        $keys.Count | Should -Be 0
    }
}
