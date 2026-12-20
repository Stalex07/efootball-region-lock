# The samples are replaced by fakes: nothing here uses the network.
BeforeAll {
    Import-Module "$PSScriptRoot\..\src\Measurement.psm1" -Force
    Import-Module "$PSScriptRoot\..\src\LivePing.psm1" -Force

    function New-Row([string]$Region, $Ping, [string]$Address = '1.1.1.1', [bool]$Zone = $false) {
        [pscustomobject]@{ Provider = 'Amazon'; Region = $Region; Location = ''; Ping = $Ping; Jitter = 0; IsZone = $Zone; Address = $Address; Decision = 'Kept'; Blocked = $false }
    }
    # Stands for a runspace pool job that already finished with the value Out.
    function New-FakeJob($Out, [bool]$Completed = $true) {
        $ps = [pscustomobject]@{ Out = $Out }
        $ps | Add-Member ScriptMethod EndInvoke { param($h) if ($this.Out -eq 'boom') { throw 'failed' }; , @($this.Out | Where-Object { $null -ne $_ }) }
        $ps | Add-Member ScriptMethod Dispose { }
        [pscustomobject]@{ Ps = $ps; Handle = [pscustomobject]@{ IsCompleted = $Completed } }
    }
}

Describe 'Get-LiveTargets' {
    BeforeAll { $script:rows = @((New-Row 'lima' 1), (New-Row 'limit' 100), (New-Row 'far' 101), (New-Row 'silent' $null)) }

    It 'takes only the measured servers within the limit' {
        (Get-LiveTargets $rows 100).Region -join ' ' | Should -Be 'lima limit'
    }
    It 'follows the limit when it changes' {
        @(Get-LiveTargets $rows 10).Count | Should -Be 1
        @(Get-LiveTargets $rows 500).Count | Should -Be 3 -Because 'a server that never answered has no latency to compare'
    }
    It 'returns nothing when no server is close enough' {
        @(Get-LiveTargets @((New-Row 'far' 300)) 100).Count | Should -Be 0
    }
}

Describe 'Get-RoundWait' {
    It 'completes the interval after a quick round' { Get-RoundWait 400 2500 | Should -Be 2100 }
    It 'does not wait after a round that took longer than the interval' { Get-RoundWait 4000 2500 | Should -Be 0 }
}

Describe 'One round' {
    It 'reports real values, servers that do not answer and servers still being searched' {
        InModuleScope LivePing -Parameters @{ Rows = @((New-Row 'lima' 1), (New-Row 'mute' 9), (New-Row 'broken' 9), (New-Row 'lost' 9), (New-Row 'new' 9))
                                              Fakes = @{ a = (New-FakeJob 7); b = (New-FakeJob $null); c = (New-FakeJob 'boom') } } {
            param($Rows, $Fakes)
            Mock Start-PoolJob { $Fakes[[string]$Arguments[0]] }
            $round = Measure-Round $null $Rows @{ 'Amazon/lima' = 'a'; 'Amazon/mute' = 'b'; 'Amazon/broken' = 'c'; 'Amazon/lost' = '' } { $false }
            $round['Amazon/lima'] | Should -Be 7
            $round['Amazon/mute'] | Should -Be 'NoReply'
            $round['Amazon/broken'] | Should -Be 'NoReply'
            $round['Amazon/lost'] | Should -Be 'NoReply'
            $round['Amazon/new'] | Should -Be 'Searching'
            Should -Invoke Start-PoolJob -Times 3 -Exactly
        }
    }
    It 'gives up at once when it is told to stop, even with samples on their way' {
        InModuleScope LivePing -Parameters @{ Rows = @(New-Row 'slow' 9); FakeJob = (New-FakeJob 1 $false) } {
            param($Rows, $FakeJob)
            Mock Start-PoolJob { $FakeJob }
            Measure-Round $null $Rows @{ 'Amazon/slow' = 'a' } { $true } | Should -BeNullOrEmpty
        }
    }
}

Describe 'Looking for addresses' {
    It 'uses the address of the measurement, and looks for a missing one only once' {
        InModuleScope LivePing -Parameters @{ Rows = @((New-Row 'known' 1 '2.2.2.2'), (New-Row 'zone' 5 '' $true), (New-Row 'nobody' 6 '' $true)); Found = (New-FakeJob '9.9.9.9'); None = (New-FakeJob $null) } {
            param($Rows, $Found, $None)
            Mock Get-MeasureTargets { 'known', 'zone', 'nobody', 'other' | ForEach-Object { [pscustomobject]@{ Provider = 'Amazon'; Region = $_; IsZone = $true; Cidrs = @('9.9.9.0/24') } } }
            Mock Start-PoolJob { if ($Arguments[0].Region -eq 'zone') { $Found } else { $None } }
            $addresses = @{}; $pending = @{}
            1..4 | ForEach-Object { Update-Addresses $null $Rows $null $addresses $pending }
            $addresses['Amazon/known'] | Should -Be '2.2.2.2'
            $addresses['Amazon/zone'] | Should -Be '9.9.9.9'
            $addresses['Amazon/nobody'] | Should -Be ''
            Should -Invoke Start-PoolJob -Times 2 -Exactly
        }
    }
}

Describe 'Invoke-LivePing' {
    BeforeAll {
        Mock -ModuleName LivePing New-MeasurePool { $p = [pscustomobject]@{ Size = $Size }; $p | Add-Member ScriptMethod Close { }; $p | Add-Member ScriptMethod Dispose { $global:LivePoolsClosed++ }; $p }
        Mock -ModuleName LivePing Start-Sleep { }
        Mock -ModuleName LivePing Update-Addresses { }
    }
    BeforeEach { $global:LivePoolsClosed = 0; $script:n = 0; $script:running = 0; $script:seen = @() }
    AfterAll { Remove-Variable LivePoolsClosed -Scope Global }

    It 'never overlaps rounds and stops when told to' {
        Mock -ModuleName LivePing Measure-Round { @{ 'Amazon/lima' = 5 } }
        $log = New-Object System.Collections.Generic.List[string]
        Invoke-LivePing @(New-Row 'lima' 1) $null @{} { $log.Add('start'); 100 } { $script:n -ge 3 } { param($Round) $script:n++; $log.Add('end') } 1
        $log -join ' ' | Should -Be 'start end start end start end'
        $LivePoolsClosed | Should -Be 2
    }
    It 'asks for the limit again before every round' {
        Mock -ModuleName LivePing Measure-Round { $h = @{}; foreach ($r in $Rows) { $h[$r.Region] = 1 }; $h }
        Invoke-LivePing @((New-Row 'lima' 1), (New-Row 'miami' 65)) $null @{} { if ($script:n -eq 0) { 100 } else { 30 } } { $script:n -ge 2 } { param($Round) $script:n++; $script:seen += $Round.Count } 1
        $seen -join ' ' | Should -Be '2 1'
    }
    It 'does not report a round that was interrupted' {
        Mock -ModuleName LivePing Measure-Round { $null }
        Invoke-LivePing @(New-Row 'lima' 1) $null @{} { 100 } { $false } { $script:n++ } 1
        $n | Should -Be 0
        $LivePoolsClosed | Should -Be 2
    }
    It 'closes its runspaces even if something fails' {
        Mock -ModuleName LivePing Measure-Round { throw 'unexpected' }
        { Invoke-LivePing @(New-Row 'lima' 1) $null @{} { 100 } { $false } { } 1 } | Should -Throw 'unexpected'
        $LivePoolsClosed | Should -Be 2
    }
    It 'changes nothing in the results' {
        Mock -ModuleName LivePing Measure-Round { @{ 'Amazon/lima' = 999 } }
        $rows = @((New-Row 'lima' 1), (New-Row 'miami' 65)); $before = $rows | ConvertTo-Json
        Invoke-LivePing $rows $null @{} { 100 } { $script:n -ge 2 } { $script:n++ } 1
        $rows | ConvertTo-Json | Should -Be $before
    }
}
