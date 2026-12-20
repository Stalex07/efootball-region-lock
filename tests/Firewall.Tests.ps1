# Get-BlockRanges only does arithmetic with lists, and the other tests replace every firewall
# cmdlet with a fake: nothing here reads or changes the real firewall.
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

Describe 'When Windows rejects a change' {
    # The real cmdlets report a rejection as an error that does not stop the script by itself.
    BeforeAll {
        $script:savedPreference = $global:ErrorActionPreference
        $global:ErrorActionPreference = 'Continue'      # an open PowerShell console, where the bug happened
        $script:old = [pscustomobject]@{ Name = 'old'; DisplayName = 'eFootball Region Lock #1'; Description = 'Created by eFootball Region Lock v1' }
        Mock -ModuleName Firewall Get-ToolRules { , @($old) }
        Mock -ModuleName Firewall Get-NetFirewallRule { throw 'the real firewall must not be used' }
        Mock -ModuleName Firewall Remove-NetFirewallRule { } -RemoveParameterType InputObject
        $script:targets = @(@{ Program = 'C:\game\eFootball.exe' })
        $script:kept = @([pscustomobject]@{ Provider = 'Amazon'; Region = 'lima'; Location = 'Lima'; Ping = 1 })
    }
    AfterAll { $global:ErrorActionPreference = $savedPreference }

    It 'fails, undoes the new rules and keeps the old ones' {
        $script:n = 0
        Mock -ModuleName Firewall New-NetFirewallRule {
            $script:n++
            if ($script:n -eq 2) {
                # Like the real one: it only stops the script when it is told to.
                $action = 'Continue'; if ($PesterBoundParameters.ContainsKey('ErrorAction')) { $action = $PesterBoundParameters.ErrorAction }
                Write-Error 'Access denied' -ErrorAction $action
            } else { [pscustomobject]@{ Name = "new-$script:n" } }
        }
        { Install-ToolRules $targets @('1.0.0.0/8') $kept 'Test' 100 4 2 2>$null } | Should -Throw '*Access denied*'
        Should -Invoke -ModuleName Firewall Remove-NetFirewallRule -Times 1 -Exactly -ParameterFilter { $Name -eq 'new-1' }
        Should -Invoke -ModuleName Firewall Remove-NetFirewallRule -Times 1 -Exactly
    }
    It 'replaces the old rules when everything goes well' {
        Mock -ModuleName Firewall New-NetFirewallRule { [pscustomobject]@{ Name = 'new' } }
        Mock -ModuleName Firewall Get-ToolRules { , @() }
        $r = Install-ToolRules $targets @(1..401 | ForEach-Object { "1.0.$_.0/24" }) $kept 'Test' 100 4 2
        $r.Created | Should -Be 4 -Because '401 ranges are 2 rules of at most 400, for UDP and for TCP'
        Should -Invoke -ModuleName Firewall New-NetFirewallRule -Times 2 -Exactly -ParameterFilter { $Protocol -eq 'TCP' }
    }
    It 'always asks Windows to stop at the first error' {
        $calls = [Management.Automation.Language.Parser]::ParseFile((Resolve-Path "$PSScriptRoot\..\src\Firewall.psm1"), [ref]$null, [ref]$null).FindAll({
            $args[0] -is [Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -in 'New-NetFirewallRule', 'Remove-NetFirewallRule' }, $true)
        $calls.Count | Should -Be 4
        $calls | ForEach-Object { $_.Extent.Text | Should -Match '-ErrorAction (Stop|SilentlyContinue)' }
        @($calls | Where-Object { $_.Extent.Text -match 'SilentlyContinue' }).Count | Should -Be 1 -Because 'only the clean-up after a failure may ignore errors'
    }
}
