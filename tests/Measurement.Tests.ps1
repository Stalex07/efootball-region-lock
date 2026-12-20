BeforeAll {
    Import-Module "$PSScriptRoot\..\src\Measurement.psm1" -Force
}

Describe 'Get-Stats' {
    It 'needs at least 3 samples' {
        Get-Stats @() | Should -BeNullOrEmpty
        Get-Stats @(10, 20) | Should -BeNullOrEmpty
    }
    It 'takes the middle value of an odd number of samples' {
        (Get-Stats @(50, 10, 30)).Median | Should -Be 30
    }
    It 'averages the two middle values of an even number of samples' {
        (Get-Stats @(10, 40, 20, 30)).Median | Should -Be 25
    }
    It 'is not fooled by one spike' {
        (Get-Stats @(31, 32, 900, 31, 33)).Median | Should -Be 32
    }
    It 'measures jitter between consecutive samples, in the order they came' {
        (Get-Stats @(10, 20, 10, 20)).Jitter | Should -Be 10
        (Get-Stats @(10, 10, 20, 20)).Jitter | Should -Be 3
        (Get-Stats @(7, 7, 7)).Jitter | Should -Be 0
    }
    It 'returns whole numbers' {
        $s = Get-Stats @(1.2, 1.4, 1.9)
        $s.Median | Should -BeOfType [int]
        $s.Jitter | Should -BeOfType [int]
    }
}

Describe 'Measure-Once' {
    It 'times a connection for a region and rounds it' {
        Mock -ModuleName Measurement Measure-TcpSample { 31.6 }
        Measure-Once '1.2.3.4' $false | Should -Be 32
        Should -Invoke -ModuleName Measurement Measure-TcpSample -Times 1 -Exactly -ParameterFilter { $Ip -eq '1.2.3.4' -and $Port -eq 443 -and $TimeoutMs -eq 1000 }
    }
    It 'returns nothing, not a number, when there is no answer' {
        Mock -ModuleName Measurement Measure-TcpSample { }
        Measure-Once '1.2.3.4' $false | Should -BeNullOrEmpty
    }
    It 'pings a Local Zone: <Status> gives "<Expected>"' -ForEach @(@{ Status = 'Success'; Expected = '7' }, @{ Status = 'TimedOut'; Expected = '' }) {
        $fake = [pscustomobject]@{ Status = $Status }
        $fake | Add-Member ScriptMethod Send { param($a, $t) [pscustomobject]@{ Status = $this.Status; RoundtripTime = 7 } }
        $fake | Add-Member ScriptMethod Dispose { }
        Mock -ModuleName Measurement New-Object { $fake }
        "$(Measure-Once '1.2.3.4' $true)" | Should -Be $Expected
    }
}

Describe 'The saved measurement' {
    It 'keeps its format: it does not store the addresses' {
        Mock -ModuleName Measurement Initialize-DataFolder { }
        Mock -ModuleName Measurement Set-Content { $global:LiveJson = $Value }
        $stats = [pscustomobject]@{ Median = 5; Jitter = 1; Address = '9.9.9.9' }
        Save-Measurement @(New-Result 'Amazon' 'us-east-1-lim-1' 'Lima' $stats $true)
        $row = ($global:LiveJson | ConvertFrom-Json).Results[0]; Remove-Variable LiveJson -Scope Global
        $row.PSObject.Properties.Name -join ' ' | Should -Be 'Provider Region Location Ping Jitter IsZone'
    }
}
