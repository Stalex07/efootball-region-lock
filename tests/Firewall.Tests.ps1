# Get-BlockRanges only does arithmetic with lists: nothing here reads or changes the firewall.
BeforeAll {
    Import-Module "$PSScriptRoot\..\src\Firewall.psm1" -Force

    $script:lists = [pscustomobject]@{
        Gcp = [pscustomobject]@{ prefixes = @(
            [pscustomobject]@{ ipv4Prefix = '34.1.0.0/16'; scope = 'far-google' }
            [pscustomobject]@{ ipv6Prefix = '2600:1900::/28'; scope = 'far-google' }
            [pscustomobject]@{ ipv4Prefix = '34.2.0.0/16'; scope = 'near-google' }
            [pscustomobject]@{ ipv4Prefix = '34.3.0.0/16'; scope = 'global' }
        ) }
        Aws = [pscustomobject]@{
            prefixes = @(
                [pscustomobject]@{ ip_prefix = '52.1.0.0/16'; region = 'us-east-1'; network_border_group = 'us-east-1'; service = 'EC2' }
                [pscustomobject]@{ ip_prefix = '52.1.0.0/16'; region = 'us-east-1'; network_border_group = 'us-east-1'; service = 'EC2' }
                [pscustomobject]@{ ip_prefix = 'broken/99'; region = 'us-east-1'; network_border_group = 'us-east-1'; service = 'EC2' }
                [pscustomobject]@{ ip_prefix = '52.9.0.0/16'; region = 'us-east-1'; network_border_group = 'us-east-1'; service = 'S3' }
                [pscustomobject]@{ ip_prefix = '96.0.12.0/22'; region = 'us-east-1'; network_border_group = 'us-east-1-lim-1'; service = 'EC2' }
                [pscustomobject]@{ ip_prefix = '15.220.0.0/20'; region = 'us-east-1'; network_border_group = 'us-east-1-atl-1'; service = 'EC2' }
                [pscustomobject]@{ ip_prefix = '166.117.0.0/16'; region = 'GLOBAL'; network_border_group = 'GLOBAL'; service = 'GLOBALACCELERATOR' }
            )
            ipv6_prefixes = @(
                [pscustomobject]@{ ipv6_prefix = '2600:1f18::/33'; region = 'us-east-1'; network_border_group = 'us-east-1'; service = 'EC2' }
            )
        }
    }
    function New-Row([string]$Provider, [string]$Region, [bool]$Blocked) { [pscustomobject]@{ Provider = $Provider; Region = $Region; Blocked = $Blocked } }
}

Describe 'Get-BlockRanges' {
    It 'blocks nothing when no server is blocked' {
        $b = Get-BlockRanges $lists @((New-Row 'Google' 'far-google' $false), (New-Row 'Amazon' 'us-east-1' $false))
        $b.Ranges.Count | Should -Be 0
        $b.Regions | Should -Be 0
    }
    It 'returns the IPv4 and IPv6 ranges of a blocked Google region, and no others' {
        $b = Get-BlockRanges $lists @((New-Row 'Google' 'far-google' $true), (New-Row 'Google' 'near-google' $false))
        ($b.Ranges | Sort-Object) -join ' ' | Should -Be '2600:1900::/28 34.1.0.0/16'
        $b.Regions | Should -Be 1
    }
    It 'blocks a whole Amazon region without touching its Local Zones' {
        $b = Get-BlockRanges $lists @((New-Row 'Amazon' 'us-east-1' $true), (New-Row 'Amazon' 'us-east-1-lim-1' $false))
        $b.Ranges | Should -Not -Contain '96.0.12.0/22'
        $b.Ranges | Should -Contain '2600:1f18::/33'
    }
    It 'blocks one Local Zone without touching its region or the other zones' {
        (Get-BlockRanges $lists @((New-Row 'Amazon' 'us-east-1-atl-1' $true))).Ranges | Should -Be '15.220.0.0/20'
    }
    It 'lists a repeated range once, skips other Amazon services and counts malformed ranges' {
        $b = Get-BlockRanges $lists @((New-Row 'Amazon' 'us-east-1' $true))
        @($b.Ranges | Where-Object { $_ -eq '52.1.0.0/16' }).Count | Should -Be 1
        $b.Ranges | Should -Not -Contain '52.9.0.0/16'
        $b.Ranges | Should -Not -Contain 'broken/99'
        $b.Invalid | Should -Be 1
    }
    It 'never blocks Global Accelerator or Google global addresses' {
        $all = @('far-google', 'near-google' | ForEach-Object { New-Row 'Google' $_ $true }) + @('us-east-1', 'us-east-1-lim-1', 'us-east-1-atl-1' | ForEach-Object { New-Row 'Amazon' $_ $true })
        $b = Get-BlockRanges $lists $all
        $b.Ranges | Should -Not -Contain '166.117.0.0/16'
        $b.Ranges | Should -Not -Contain '34.3.0.0/16'
        $b.Regions | Should -Be 5
    }
}
