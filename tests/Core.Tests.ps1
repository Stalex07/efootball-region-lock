BeforeAll {
    Import-Module "$PSScriptRoot\..\src\Core.psm1" -Force
}

Describe 'ConvertTo-IPv4Number' {
    It 'converts <Ip> to <Number>' -ForEach @(
        @{ Ip = '0.0.0.0'; Number = 0 }
        @{ Ip = '0.0.1.0'; Number = 256 }
        @{ Ip = '96.0.12.10'; Number = 1610615818 }
        @{ Ip = '255.255.255.255'; Number = 4294967295 }
    ) {
        ConvertTo-IPv4Number $Ip | Should -Be $Number
    }
    It 'returns nothing for "<_>"' -ForEach @('', 'hello', '256.1.1.1', '2600:1f00::1') {
        ConvertTo-IPv4Number $_ | Should -BeNullOrEmpty
    }
}

Describe 'Test-Cidr' {
    It 'accepts <_>' -ForEach @('96.0.12.0/22', '10.0.0.0/0', '1.2.3.4/32', '2600:1f00::/24', '::/128') {
        Test-Cidr $_ | Should -BeTrue
    }
    It 'rejects "<_>"' -ForEach @('', '   ', '1.2.3.4', '1.2.3.4/33', '1.2.3.4/-1', '1.2.3.4/x', '1.2.3.4/8/8', 'lima/22', '2600:1f00::/129') {
        Test-Cidr $_ | Should -BeFalse
    }
}

Describe 'Test-InCidr' {
    It '<Ip> in <Cidr> is <Expected>' -ForEach @(
        @{ Ip = '96.0.12.0'; Cidr = '96.0.12.0/22'; Expected = $true }
        @{ Ip = '96.0.15.255'; Cidr = '96.0.12.0/22'; Expected = $true }
        @{ Ip = '96.0.16.0'; Cidr = '96.0.12.0/22'; Expected = $false }
        @{ Ip = '96.0.11.255'; Cidr = '96.0.12.0/22'; Expected = $false }
        @{ Ip = '1.2.3.4'; Cidr = '1.2.3.4/32'; Expected = $true }
        @{ Ip = '200.1.1.1'; Cidr = '0.0.0.0/0'; Expected = $true }
        @{ Ip = 'not an ip'; Cidr = '0.0.0.0/0'; Expected = $false }
        @{ Ip = '2600:1f00::1'; Cidr = '96.0.12.0/22'; Expected = $false }
    ) {
        Test-InCidr $Ip $Cidr | Should -Be $Expected
    }
}

Describe 'Default settings' {
    It 'are the same in Core and in the parameters of the console' {
        $ast = [Management.Automation.Language.Parser]::ParseFile((Resolve-Path "$PSScriptRoot\..\eFootball-RegionLock.ps1"), [ref]$null, [ref]$null)
        $core = Get-DefaultSettings
        foreach ($name in $core.PSObject.Properties.Name) {
            $param = $ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $name }
            $param.DefaultValue.Value | Should -Be $core.$name -Because "-$name must match Get-DefaultSettings"
        }
    }
}
