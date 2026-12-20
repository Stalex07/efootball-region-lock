# LivePing: keeps taking one real sample per server, round after round, until told to stop.
# It only reports what it measured: it never changes the results, the selection or any file.
# Depends on Data, Measurement and Selection.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot 'Data.psm1')
Import-Module (Join-Path $PSScriptRoot 'Measurement.psm1')
Import-Module (Join-Path $PSScriptRoot 'Selection.psm1')

function Get-LiveTargets($Results, [int]$Limit) {
    # Only the servers whose MEASURED latency is within the limit.
    @($Results | Where-Object { $null -ne $_.Ping -and $_.Ping -le $Limit })
}

function Get-RoundWait([int]$ElapsedMs, [int]$IntervalMs) {
    # A round that took too long is followed by the next one at once, never overlapped.
    [Math]::Max(0, $IntervalMs - $ElapsedMs)
}

function Start-PoolJob($Pool, [string]$Script, [object[]]$Arguments) {
    $ps = [PowerShell]::Create()
    $ps.RunspacePool = $Pool
    [void]$ps.AddScript($Script)
    foreach ($a in $Arguments) { [void]$ps.AddArgument($a) }
    [pscustomobject]@{ Ps = $ps; Handle = $ps.BeginInvoke() }
}

function Receive-PoolJob($Job) {
    # The last thing the job returned, or $null if it returned nothing or failed.
    try { $out = $Job.Ps.EndInvoke($Job.Handle); if ($out.Count -gt 0) { $out[$out.Count - 1] } } catch { } finally { $Job.Ps.Dispose() }
}

function Update-Addresses($Pool, $Rows, $Lists, [hashtable]$Addresses, [hashtable]$Pending) {
    # Addresses ends up with one entry per server: its address, or '' when none was found.
    # Each server is looked for only once; meanwhile it stays in Pending.
    foreach ($key in @($Pending.Keys)) {
        if (-not $Pending[$key].Handle.IsCompleted) { continue }
        $Addresses[$key] = "$(Receive-PoolJob $Pending[$key])"
        $Pending.Remove($key)
    }
    $missing = @()
    foreach ($row in $Rows) {
        $key = Get-ServerKey $row
        if ($row.Address) { $Addresses[$key] = $row.Address }
        elseif (-not $Addresses.ContainsKey($key) -and -not $Pending.ContainsKey($key)) { $missing += $key }
    }
    if ($missing.Count -eq 0) { return }
    foreach ($t in Get-MeasureTargets $Lists) {      # it knows the IP ranges of each Local Zone
        $key = Get-ServerKey $t
        if ($missing -contains $key) { $Pending[$key] = Start-PoolJob $Pool 'param($T) Find-ServerAddress $T' @($t) }
    }
}

function Measure-Round($Pool, $Rows, [hashtable]$Addresses, [scriptblock]$ShouldStop) {
    # One sample of every server at the same time. Returns server key -> ms, 'NoReply' or
    # 'Searching' (its address is still being looked for), or $null if it was told to stop.
    $round = @{}; $jobs = @{}
    foreach ($row in $Rows) {
        $key = Get-ServerKey $row
        if (-not $Addresses.ContainsKey($key)) { $round[$key] = 'Searching' }
        elseif (-not $Addresses[$key]) { $round[$key] = 'NoReply' }
        else { $jobs[$key] = Start-PoolJob $Pool 'param($A, $Z) Measure-Once $A $Z' @($Addresses[$key], $row.IsZone) }
    }
    while (@($jobs.Values | Where-Object { -not $_.Handle.IsCompleted }).Count -gt 0) {
        if (& $ShouldStop) { return $null }
        Start-Sleep -Milliseconds 25
    }
    foreach ($key in $jobs.Keys) {
        $ms = Receive-PoolJob $jobs[$key]
        $round[$key] = $(if ($null -eq $ms) { 'NoReply' } else { $ms })
    }
    $round
}

function Invoke-LivePing($Results, $Lists, [hashtable]$Addresses, [scriptblock]$GetLimit, [scriptblock]$ShouldStop, [scriptblock]$OnRound, [int]$IntervalMs = 2500) {
    # Runs until ShouldStop. GetLimit is asked again before every round, so the servers change as
    # soon as the limit does. OnRound receives what Measure-Round returns.
    # Addresses is filled in here and can be given again the next time, to not look for them twice.
    $samplePool = New-MeasurePool 16
    $searchPool = New-MeasurePool 2        # each search pings ~300 addresses at once: few at a time
    $pending = @{}
    try {
        while (-not (& $ShouldStop)) {
            $clock = [Diagnostics.Stopwatch]::StartNew()
            $rows = Get-LiveTargets $Results (& $GetLimit)
            Update-Addresses $searchPool $rows $Lists $Addresses $pending
            $round = Measure-Round $samplePool $rows $Addresses $ShouldStop
            if ($null -eq $round -or (& $ShouldStop)) { break }
            [void](& $OnRound $round)
            while (($wait = Get-RoundWait $clock.ElapsedMilliseconds $IntervalMs) -gt 0 -and -not (& $ShouldStop)) {
                Start-Sleep -Milliseconds ([Math]::Min(100, $wait))
            }
        }
    } finally {
        foreach ($pool in $samplePool, $searchPool) { $pool.Close(); $pool.Dispose() }
    }
}

Export-ModuleMember -Function Get-LiveTargets, Get-RoundWait, Invoke-LivePing
