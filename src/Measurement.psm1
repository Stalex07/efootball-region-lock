# Measurement: how far every server is (TCP connect time and ping), and the saved last result.
# Depends on Core.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot 'Core.psm1')

# Google's official regional endpoints (<service>.<region>.rep.googleapis.com) are served
# inside each region, so the time to connect to them is the latency to that region.
$GcpProbeServices = @('storage', 'compute')

$MeasurementFile = Join-Path (Get-AppInfo).DataDir 'last-measurement.json'

function Get-Stats([double[]]$Values) {
    # Median = typical latency. Jitter = average change between consecutive samples.
    if ($Values.Count -lt 3) { return $null }
    $sorted = @($Values | Sort-Object)
    $mid = [int][math]::Floor($sorted.Count / 2)
    if ($sorted.Count % 2 -eq 1) { $median = $sorted[$mid] } else { $median = ($sorted[$mid - 1] + $sorted[$mid]) / 2 }
    $diff = 0.0
    for ($i = 1; $i -lt $Values.Count; $i++) { $diff += [math]::Abs($Values[$i] - $Values[$i - 1]) }
    [pscustomobject]@{
        Median = [int][math]::Round($median)
        Jitter = [int][math]::Round($diff / ($Values.Count - 1))
    }
}

# ---------------------------------------------------------------- probes
# Whatever measures a server also says which address answered (Address), so it can be measured
# again later without looking for it.

function Resolve-IPv4([string]$HostName) {
    try { [Net.Dns]::GetHostAddresses($HostName) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1 } catch { $null }
}

function Measure-TcpSample($Ip, [int]$Port, [int]$TimeoutMs) {
    # Time to open one connection, in ms, or $null if it was not opened.
    $tc = New-Object Net.Sockets.TcpClient
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $ok = $tc.ConnectAsync($Ip, $Port).Wait($TimeoutMs)
        $sw.Stop()
        if ($ok -and $tc.Connected) { $sw.Elapsed.TotalMilliseconds }
    } catch { $sw.Stop() } finally { $tc.Close() }
}

function Add-Address($Stats, $Address) {
    if ($Stats) { $Stats | Add-Member -NotePropertyName Address -NotePropertyValue ([string]$Address) -PassThru }
}

function Measure-Tcp([string]$HostName, [int]$Port = 443, [int]$Samples = 5) {
    $ip = Resolve-IPv4 $HostName
    if (-not $ip) { return $null }
    $vals = @()
    for ($i = 0; $i -lt $Samples; $i++) {
        $ms = Measure-TcpSample $ip $Port 3000
        if ($null -ne $ms) { $vals += $ms }
    }
    Add-Address (Get-Stats $vals) $ip
}

function Measure-Icmp([string]$Ip, [int]$Count = 10, [int]$IntervalMs = 300) {
    $ping = New-Object Net.NetworkInformation.Ping
    $vals = @()
    $lost = 0
    for ($i = 0; $i -lt $Count; $i++) {
        try {
            $r = $ping.Send($Ip, 1000)
            if ($r.Status -eq 'Success') { $vals += [double]$r.RoundtripTime } else { $lost++ }
        } catch { $lost++ }
        Start-Sleep -Milliseconds $IntervalMs
    }
    $ping.Dispose()
    $stats = Get-Stats $vals
    [pscustomobject]@{
        Ping   = $(if ($stats) { $stats.Median } else { $null })
        Jitter = $(if ($stats) { $stats.Jitter } else { $null })
        Loss   = [int][math]::Round(100 * $lost / $Count)
    }
}

function Test-PingReply([string]$Ip, [int]$Tries = 3) {
    $p = New-Object Net.NetworkInformation.Ping
    try {
        for ($i = 0; $i -lt $Tries; $i++) {
            try { if ($p.Send($Ip, 1000).Status -eq 'Success') { return $true } } catch { }
        }
        $false
    } finally { $p.Dispose() }
}

function Measure-GcpRegion([string]$Region) {
    # Tries each official regional endpoint until one resolves and answers.
    foreach ($svc in $GcpProbeServices) {
        $stats = Measure-Tcp "$svc.$Region.rep.googleapis.com"
        if ($stats) { return $stats }
    }
    $null
}

function Get-ZoneProbeAddresses([string[]]$Cidrs) {
    # Addresses spread over the IPv4 ranges of a zone. Only a few of them are running servers
    # that answer ping (in Buenos Aires about 1 in 40), and they are usually at the start of a
    # range, so: the first 40 addresses of each range plus a sample of the rest. At most ~300,
    # all pinged at the same time, so it still takes about one second.
    $cidrs = @($Cidrs | Select-Object -First 4)
    if ($cidrs.Count -eq 0) { return @() }
    $perRange = [int][math]::Floor(300 / $cidrs.Count)
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($cidr in $cidrs) {
        $parts = $cidr.Split('/')
        $n = ConvertTo-IPv4Number $parts[0]
        if ($null -eq $n) { continue }
        $size = [int64][math]::Pow(2, 32 - [int]$parts[1])
        $offsets = New-Object 'System.Collections.Generic.SortedSet[int64]'
        for ($o = 1; $o -le 40 -and $o -lt $size - 1; $o++) { [void]$offsets.Add($o) }
        foreach ($o in 50, 100, 200, 300, 500, 1000, 1500, 2000) { if ($o -lt $size - 1) { [void]$offsets.Add($o) } }
        $step = [int64][math]::Max(16, [math]::Floor($size / ($perRange - 40)))
        for ($o = 41; $o -lt $size - 1 -and $offsets.Count -lt $perRange; $o += $step) { [void]$offsets.Add($o) }
        foreach ($off in $offsets) {
            $x = $n + $off
            $list.Add(('{0}.{1}.{2}.{3}' -f (($x -shr 24) -band 255), (($x -shr 16) -band 255), (($x -shr 8) -band 255), ($x -band 255)))
        }
    }
    $list
}

function Find-PingableAddress([string[]]$Cidrs) {
    # Pings a few addresses of the ranges all at once and returns the one that answers
    # fastest, or $null. Only ICMP ping is sent.
    $cands = @(Get-ZoneProbeAddresses $Cidrs)
    if ($cands.Count -eq 0) { return $null }
    $pingers = @(); $tasks = @()
    foreach ($ip in $cands) {
        $pg = New-Object Net.NetworkInformation.Ping
        $pingers += $pg
        $tasks += $pg.SendPingAsync($ip, 800)
    }
    try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$tasks, 3000) } catch { }
    $best = $null; $bestRtt = [int64]::MaxValue
    for ($i = 0; $i -lt $tasks.Count; $i++) {
        $t = $tasks[$i]
        if ($t.Status -ne 'RanToCompletion') { continue }
        if ($t.Result.Status -eq 'Success' -and $t.Result.RoundtripTime -lt $bestRtt) { $best = $cands[$i]; $bestRtt = $t.Result.RoundtripTime }
    }
    $pingers | ForEach-Object { $_.Dispose() }
    $best
}

function Measure-AwsZone([string[]]$Cidrs) {
    # Local Zones have no public test endpoint, so: find a server inside the zone that
    # answers ping and measure it 5 times.
    $best = Find-PingableAddress $Cidrs
    if (-not $best) { return $null }
    $ping = New-Object Net.NetworkInformation.Ping
    $vals = @()
    for ($i = 0; $i -lt 5; $i++) {
        try { $r = $ping.Send($best, 1000); if ($r.Status -eq 'Success') { $vals += [double]$r.RoundtripTime } } catch { }
    }
    $ping.Dispose()
    Add-Address (Get-Stats $vals) $best
}

# ---------------------------------------------------------------- every server

function New-Result($Provider, $Region, $Location, $Stats, [bool]$IsZone = $false) {
    $ping = $null; $jit = $null; $address = ''
    if ($Stats) { $ping = $Stats.Median; $jit = $Stats.Jitter; $address = $Stats.Address }
    [pscustomobject]@{ Provider = $Provider; Region = $Region; Location = $Location; Ping = $ping; Jitter = $jit; IsZone = $IsZone; Address = $address; Decision = ''; Blocked = $false }
}

function Get-TargetLabel($Target) {
    if ($Target.Provider -eq 'Google') { return "Google Cloud: $($Target.Region)" }
    if ($Target.IsZone) { return "Amazon Local Zone: $($Target.Region)" }
    "Amazon: $($Target.Region)"
}

function Measure-Target($Target) {
    # One probe that cannot be sent must not lose the whole server: go on with the others.
    $ErrorActionPreference = 'Continue'
    if ($Target.Provider -eq 'Google') { $stats = Measure-GcpRegion $Target.Region }
    elseif ($Target.IsZone) { $stats = Measure-AwsZone $Target.Cidrs }
    else { $stats = Measure-Tcp "ec2.$($Target.Region).amazonaws.com" }
    New-Result $Target.Provider $Target.Region $Target.Location $stats $Target.IsZone
}

function New-MeasurePool([int]$Size) {
    # Runspaces that already loaded this module, to measure Size servers at the same time.
    $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $iss.ImportPSModule([string[]]@(Join-Path $PSScriptRoot 'Measurement.psm1'))
    $pool = [RunspaceFactory]::CreateRunspacePool($iss)
    [void]$pool.SetMaxRunspaces($Size)
    $pool.Open()
    $pool
}

function Measure-AllTargets($Targets, [scriptblock]$OnProgress) {
    # Measures many servers at the same time instead of one by one: full regions 16 at once,
    # Local Zones 2 at once (each zone already pings ~300 addresses in one burst; with more
    # zones in parallel some far zones stop answering, with 2 none are lost). Each server still gets its own 5 samples.
    # Results come back in the same order as $Targets.
    $list = @($Targets)
    $results = New-Object 'object[]' $list.Count
    $done = 0
    foreach ($phase in @(@{ Zones = $false; Size = 16 }, @{ Zones = $true; Size = 2 })) {
        $idx = @(for ($i = 0; $i -lt $list.Count; $i++) { if ([bool]$list[$i].IsZone -eq $phase.Zones) { $i } })
        if ($idx.Count -eq 0) { continue }
        $pool = New-MeasurePool $phase.Size
        try {
            $jobs = @(foreach ($i in $idx) {
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                [void]$ps.AddScript('param($T) Measure-Target $T').AddArgument($list[$i])
                [pscustomobject]@{ Index = $i; Ps = $ps; Handle = $ps.BeginInvoke(); Done = $false }
            })
            $pending = $jobs.Count
            while ($pending -gt 0) {
                foreach ($j in $jobs) {
                    if ($j.Done -or -not $j.Handle.IsCompleted) { continue }
                    $j.Done = $true; $pending--
                    $r = $null
                    try { $out = $j.Ps.EndInvoke($j.Handle); if ($out.Count -gt 0) { $r = $out[$out.Count - 1] } } catch { }
                    $t = $list[$j.Index]
                    if (-not $r) { $r = New-Result $t.Provider $t.Region $t.Location $null $t.IsZone }
                    $results[$j.Index] = $r
                    $j.Ps.Dispose()
                    $done++
                    if ($OnProgress) { & $OnProgress $done $list.Count (Get-TargetLabel $t) }
                }
                if ($pending -gt 0) { Start-Sleep -Milliseconds 100 }
            }
        } finally {
            $pool.Close(); $pool.Dispose()
        }
    }
    ,$results
}

# ---------------------------------------------------------------- one sample

function Find-ServerAddress($Target) {
    # The address to measure for a server whose Address is not known (a saved measurement does
    # not keep it). Same places as the full measurement. $null if nothing answers.
    if ($Target.IsZone) { return (Find-PingableAddress $Target.Cidrs) }
    $names = @("ec2.$($Target.Region).amazonaws.com")
    if ($Target.Provider -eq 'Google') { $names = @($GcpProbeServices | ForEach-Object { "$_.$($Target.Region).rep.googleapis.com" }) }
    foreach ($name in $names) {
        $ip = Resolve-IPv4 $name
        if ($ip -and $null -ne (Measure-TcpSample $ip 443 3000)) { return [string]$ip }
    }
    $null
}

function Measure-Once([string]$Address, [bool]$IsZone, [int]$TimeoutMs = 1000) {
    # One real sample, the same way as the full measurement: ping for Local Zones, connection
    # time for regions. Whole ms, or $null when the server did not answer in time.
    if (-not $IsZone) {
        $ms = Measure-TcpSample $Address 443 $TimeoutMs
        if ($null -eq $ms) { return $null }
        return [int][math]::Round($ms)
    }
    $ping = New-Object Net.NetworkInformation.Ping
    try { $r = $ping.Send($Address, $TimeoutMs); if ($r.Status -eq 'Success') { [int]$r.RoundtripTime } } catch { } finally { $ping.Dispose() }
}

# ---------------------------------------------------------------- last measurement

function Save-Measurement($Results) {
    # Remembers the last measurement on this PC, so the window can show it again at once.
    try {
        Initialize-DataFolder
        [pscustomobject]@{
            Version = (Get-AppInfo).Version
            Date    = (Get-Date).ToString('o')
            Results = @($Results | Select-Object Provider, Region, Location, Ping, Jitter, IsZone)
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $MeasurementFile -Encoding UTF8
    } catch { }
}

function Get-SavedMeasurement([int]$MaxHours = 24) {
    # The last measurement if it is recent enough, or $null.
    if (-not (Test-Path -LiteralPath $MeasurementFile)) { return $null }
    try {
        $j = Get-Content -LiteralPath $MeasurementFile -Raw | ConvertFrom-Json
        $date = [datetime]::Parse($j.Date, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
        if (((Get-Date) - $date).TotalHours -gt $MaxHours) { return $null }
        $results = @($j.Results | ForEach-Object {
            $ping = $null; if ($null -ne $_.Ping) { $ping = [int]$_.Ping }
            $jit = $null; if ($null -ne $_.Jitter) { $jit = [int]$_.Jitter }
            [pscustomobject]@{ Provider = $_.Provider; Region = $_.Region; Location = $_.Location; Ping = $ping; Jitter = $jit
                               IsZone = [bool]$_.IsZone; Address = ''; Decision = ''; Blocked = $false }
        })
        if ($results.Count -eq 0) { return $null }
        [pscustomobject]@{ Date = $date; Results = $results }
    } catch { $null }
}

Export-ModuleMember -Function Get-Stats, Measure-Tcp, Measure-Icmp, Test-PingReply, Measure-GcpRegion, Find-PingableAddress,
    Measure-AwsZone, New-Result, Get-TargetLabel, Measure-Target, New-MeasurePool, Measure-AllTargets,
    Find-ServerAddress, Measure-Once, Save-Measurement, Get-SavedMeasurement
