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
