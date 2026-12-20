# Match: which server the current match uses, how good the connection is, and the history.
# Depends on Core, Localization, Data and Measurement.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot 'Core.psm1')
Import-Module (Join-Path $PSScriptRoot 'Localization.psm1')
Import-Module (Join-Path $PSScriptRoot 'Data.psm1')
Import-Module (Join-Path $PSScriptRoot 'Measurement.psm1')

$HistoryFile = Join-Path (Get-AppInfo).DataDir 'match-history.csv'

# ---------------------------------------------------------------- packet capture (pktmon)

function Test-PktmonAvailable {
    [bool](Get-Command pktmon.exe -ErrorAction SilentlyContinue) -and [Environment]::OSVersion.Version.Build -ge 19041
}

function Invoke-Pktmon([string[]]$Arguments) {
    # pktmon writes normal messages (e.g. "packet monitoring is not running") to stderr.
    # Windows PowerShell 5.1 would turn them into terminating errors, so stderr is discarded
    # here and only the exit code is used to decide whether a step failed.
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & pktmon.exe @Arguments 2>$null | Out-Null
        $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Stop-PacketCapture {
    # Makes sure no capture of ours is left running.
    try { [void](Invoke-Pktmon @('stop')) } catch { }
}

function Invoke-PktmonCapture([int[]]$Ports, [int]$Seconds) {
    # Captures only packet HEADERS (first 128 bytes) of UDP and TCP traffic on the game's ports,
    # using pktmon, the packet monitor built into Windows. Nothing is changed or delayed.
    $work = Join-Path $env:TEMP ("efrl-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    $etl = Join-Path $work 'capture.etl'
    $txt = Join-Path $work 'capture.txt'
    try {
        [void](Invoke-Pktmon @('stop'))              # fine if nothing was running
        [void](Invoke-Pktmon @('filter', 'remove'))
        $i = 0
        foreach ($port in ($Ports | Select-Object -First 16)) {
            $i++
            $code = Invoke-Pktmon @('filter', 'add', ("efrl" + $i), '-p', [string]$port)
            if ($code -ne 0) { throw "pktmon filter add failed (code $code)" }
        }
        $code = Invoke-Pktmon @('start', '--capture', '--comp', 'nics', '--pkt-size', '128', '--file-name', $etl)
        if ($code -ne 0) { throw "pktmon start failed (code $code)" }
        Start-Sleep -Seconds $Seconds
        [void](Invoke-Pktmon @('stop'))
        [void](Invoke-Pktmon @('etl2txt', $etl, '--out', $txt))
        if (-not (Test-Path -LiteralPath $txt)) { throw 'pktmon etl2txt produced no output' }
        Get-Content -LiteralPath $txt
    } finally {
        [void](Invoke-Pktmon @('stop'))
        [void](Invoke-Pktmon @('filter', 'remove'))
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------- finding the match

function Get-GamePorts([int]$ProcessId) {
    # UDP ports plus the local ports of TCP connections: the game falls back to TCP when it
    # cannot reach a match server over UDP, so the match can be on either.
    $udp = @(Get-NetUDPEndpoint -OwningProcess $ProcessId -ErrorAction SilentlyContinue |
        Where-Object { $_.LocalPort -gt 0 } | Select-Object -ExpandProperty LocalPort)
    $tcp = @(Get-NetTCPConnection -OwningProcess $ProcessId -ErrorAction SilentlyContinue |
        Where-Object { $_.LocalPort -gt 0 -and $_.State -eq 'Established' -and (Test-PublicIPv4 ([string]$_.RemoteAddress)) } |
        Select-Object -ExpandProperty LocalPort)
    @($udp + $tcp | Sort-Object -Unique)
}

function Get-RemoteCounts([string[]]$Lines, [int[]]$Ports) {
    # Reads "a.b.c.d.port > e.f.g.h.port:" pairs and counts packets per public remote address.
    $counts = @{}
    $rx = [regex]'(\d{1,3}(?:\.\d{1,3}){3})\.(\d{1,5}) > (\d{1,3}(?:\.\d{1,3}){3})\.(\d{1,5}):'
    foreach ($line in $Lines) {
        $m = $rx.Match($line)
        if (-not $m.Success) { continue }
        $src = $m.Groups[1].Value; $sport = [int]$m.Groups[2].Value
        $dst = $m.Groups[3].Value; $dport = [int]$m.Groups[4].Value
        $remote = $null
        if ($Ports -contains $sport) { $remote = $dst; $rport = $dport } elseif ($Ports -contains $dport) { $remote = $src; $rport = $sport }
        # Web traffic (store, news, login) is never the match.
        if ($rport -eq 443 -or $rport -eq 80) { continue }
        if (-not $remote -or -not (Test-PublicIPv4 $remote)) { continue }
        if ($counts.ContainsKey($remote)) { $counts[$remote]++ } else { $counts[$remote] = 1 }
    }
    $counts
}

function Find-MatchPeer([string]$ProcessName, [int]$CaptureSeconds) {
    # Returns @{ Ip; Packets; ProcessId } for the busiest public peer of the game (UDP or TCP), or $null.
    $proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $proc) {
        Say "$ProcessName is not running. Open the game and start (or join) a match first." `
            "$ProcessName no esta abierto. Abre el juego y entra en un partido primero." 'Yellow'
        return $null
    }
    $ports = Get-GamePorts $proc.Id
    if ($ports.Count -eq 0) {
        Say 'The game has no network ports open right now. Try again once the match starts.' `
            'El juego no tiene puertos de red abiertos ahora mismo. Vuelve a intentarlo cuando empiece el partido.' 'Yellow'
        return $null
    }
    Say ("Looking at {0} seconds of the game's traffic (headers only, nothing is changed)..." -f $CaptureSeconds) `
        ("Observando {0} segundos del trafico del juego (solo cabeceras, no se cambia nada)..." -f $CaptureSeconds)
    try {
        $lines = Invoke-PktmonCapture $ports $CaptureSeconds
    } catch {
        Say "Packet capture failed: $($_.Exception.Message)" "Fallo la captura: $($_.Exception.Message)" 'Red'
        return $null
    }
    $counts = Get-RemoteCounts $lines $ports
    if ($counts.Count -eq 0) { return [pscustomobject]@{ Ip = $null; Packets = 0; ProcessId = $proc.Id } }
    $top = $counts.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1
    [pscustomobject]@{ Ip = $top.Key; Packets = [int]$top.Value; ProcessId = $proc.Id }
}

function Get-MatchInfo($Peer, $Table) {
    $cloud = Find-Cloud $Peer.Ip $Table
    if ($cloud) {
        $where = $cloud.Region
        if ($cloud.Location) { $where = "$($cloud.Region) ($($cloud.Location))" }
        $type = T 'Game server' 'Servidor de juego'
        if ($cloud.Kind -eq 'edge') {
            $type = T 'Game server (Amazon edge network)' 'Servidor de juego (red edge de Amazon)'
            $where = T 'Amazon edge address (exact city cannot be identified)' 'Direccion edge de Amazon (no se puede saber la ciudad exacta)'
        }
        [pscustomobject]@{ Type = 'Server'; TypeText = $type; Cloud = $cloud.Cloud; Region = $cloud.Region; Location = $cloud.Location; Where = $where; Kind = $cloud.Kind }
    } else {
        [pscustomobject]@{ Type = 'P2P'; TypeText = (T 'Peer-to-peer (directly with the other player)' 'Peer-to-peer (directo con el otro jugador)');
                           Cloud = '-'; Region = '-'; Location = '-'; Where = '-'; Kind = '' }
    }
}

function Get-PingTarget($Peer, $Info, $Lists) {
    # Some game servers (e.g. in Amazon's Lima Local Zone) ignore ping. Then another server of
    # the same zone / region that does answer is pinged instead: same building and same route,
    # so its latency is a close estimate. Estimated = $true tells the user so.
    $direct = [pscustomobject]@{ Ip = $Peer.Ip; Estimated = $false }
    if (Test-PingReply $Peer.Ip) { return $direct }
    if ($Info.Type -ne 'Server' -or $Info.Kind -eq 'edge') { return $direct }
    if ($Info.Cloud -eq 'Google Cloud') {
        $cidrs = @($Lists.Gcp.prefixes | Where-Object { $_.scope -eq $Info.Region -and $_.PSObject.Properties['ipv4Prefix'] } | ForEach-Object { $_.ipv4Prefix })
    } else {
        $cidrs = @($Lists.Aws.prefixes | Where-Object { $_.service -eq 'EC2' -and $_.network_border_group -eq $Info.Region } | ForEach-Object { $_.ip_prefix })
    }
    $cidrs = @($cidrs | Where-Object { Test-Cidr $_ } | Sort-Object -Unique)
    # The range that holds the game server itself goes first: it is the closest neighbour.
    $own = @($cidrs | Where-Object { Test-InCidr $Peer.Ip $_ })
    $ordered = @($own) + @($cidrs | Where-Object { $own -notcontains $_ })
    $proxy = Find-PingableAddress $ordered
    if ($proxy) { return [pscustomobject]@{ Ip = $proxy; Estimated = $true } }
    $direct
}

function Find-CurrentMatch([string]$ProcessName, [int]$CaptureSeconds, [scriptblock]$OnPeerFound) {
    # The whole search, shared by the console and the window. Status says how it ended:
    #   Ok        : Peer, Info (cloud, region, city), Target (the address to ping) and
    #               SourceSuffix (added to the history when the ping is an estimate) are filled in
    #   NoPktmon  : this Windows has no pktmon
    #   NoPeer    : the game is closed, has no ports open or the capture failed (already explained with Say)
    #   NoTraffic : there is traffic, but not enough to be a match
    #   NoLists   : the official IP lists could not be downloaded (already explained with Say)
    $result = [pscustomobject]@{ Status = 'Ok'; Peer = $null; Info = $null; Target = $null; SourceSuffix = '' }
    if (-not (Test-PktmonAvailable)) { $result.Status = 'NoPktmon'; return $result }
    $result.Peer = Find-MatchPeer $ProcessName $CaptureSeconds
    if (-not $result.Peer) { $result.Status = 'NoPeer'; return $result }
    if (-not $result.Peer.Ip -or $result.Peer.Packets -lt (10 * $CaptureSeconds)) { $result.Status = 'NoTraffic'; return $result }
    if ($OnPeerFound) { [void](& $OnPeerFound) }
    $lists = Get-CloudLists
    if (-not $lists) { $result.Status = 'NoLists'; return $result }
    $result.Info = Get-MatchInfo $result.Peer (New-CloudTable $lists)
    $result.Target = Get-PingTarget $result.Peer $result.Info $lists
    if ($result.Target.Estimated) { $result.SourceSuffix = ' (est.)' }
    $result
}

# ---------------------------------------------------------------- quality and live monitor

function Get-Quality($Ping, $Jitter, $Loss) {
    if ($null -eq $Ping) { return (T 'Unknown' 'Desconocida') }
    if ($Ping -le 60 -and $Jitter -le 10 -and $Loss -eq 0) { return (T 'Good' 'Buena') }
    if ($Ping -le 100 -and $Jitter -le 25 -and $Loss -le 2) { return (T 'Fair' 'Regular') }
    T 'Poor' 'Mala'
}

function Invoke-LiveMonitor([string]$Ip, [int]$ProcessId, [scriptblock]$ShouldStop, [scriptblock]$OnSample) {
    # One ping per second until ShouldStop says so, the game closes or 10 replies in a row are
    # missing (NoReply). It shows nothing itself: every second it calls OnSample with
    #   Now   : this reply in ms, or $null if it was lost
    #   Stats : median and jitter of the last 30 pings, or $null while there are fewer than 3 replies
    #   Loss  : % lost of the last 30 pings
    # ShouldStop receives how many pings were sent so far.
    $ping = New-Object Net.NetworkInformation.Ping
    $window = New-Object System.Collections.Generic.List[object]
    $all = New-Object System.Collections.Generic.List[double]
    $sent = 0; $lostTotal = 0; $failStreak = 0; $noReply = $false
    while ($true) {
        $tick = [Diagnostics.Stopwatch]::StartNew()
        if (& $ShouldStop $sent) { break }
        if (-not (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)) { break }

        $rtt = $null
        try { $r = $ping.Send($Ip, 1000); if ($r.Status -eq 'Success') { $rtt = [double]$r.RoundtripTime } } catch { }
        $sent++
        if ($null -eq $rtt) { $lostTotal++; $failStreak++ } else { $failStreak = 0; $all.Add($rtt) }
        $window.Add($rtt)
        if ($window.Count -gt 30) { $window.RemoveAt(0) }

        $ok = @($window | Where-Object { $null -ne $_ })
        $s = $null
        if ($ok.Count -ge 3) { $s = Get-Stats ([double[]]$ok) }
        $loss = [int][math]::Round(100 * ($window.Count - $ok.Count) / $window.Count)
        [void](& $OnSample ([pscustomobject]@{ Now = $rtt; Stats = $s; Loss = $loss }))

        if ($failStreak -ge 10) { $noReply = $true; break }
        $wait = 1000 - [int]$tick.ElapsedMilliseconds
        if ($wait -gt 0) { Start-Sleep -Milliseconds $wait }
    }
    $ping.Dispose()
    $stats = Get-Stats ([double[]]$all.ToArray())
    [pscustomobject]@{
        Ping    = $(if ($stats) { $stats.Median } else { $null })
        Jitter  = $(if ($stats) { $stats.Jitter } else { $null })
        Loss    = $(if ($sent -gt 0) { [int][math]::Round(100 * $lostTotal / $sent) } else { 0 })
        Sent    = $sent
        NoReply = $noReply
    }
}

# ---------------------------------------------------------------- history

function Get-HistoryPath { $HistoryFile }

function Save-History($Info, $Stats, [string]$Source) {
    # Saved only on this PC. The opponent's IP address is never saved.
    try {
        Initialize-DataFolder
        [pscustomobject]@{
            Date     = (Get-Date -Format 'yyyy-MM-dd HH:mm')
            Source   = $Source
            Type     = $Info.Type
            Cloud    = $Info.Cloud
            Region   = $Info.Region
            Location = $Info.Location
            PingMs   = $Stats.Ping
            JitterMs = $Stats.Jitter
            LossPct  = $Stats.Loss
            Quality  = (Get-Quality $Stats.Ping $Stats.Jitter $Stats.Loss)
        } | Export-Csv -LiteralPath $HistoryFile -Append -NoTypeInformation -Encoding UTF8
        return $true
    } catch {
        Say "Could not save the match history: $($_.Exception.Message)" "No se pudo guardar el historial: $($_.Exception.Message)" 'Yellow'
        return $false
    }
}

function Get-MatchHistory {
    # Every saved match, oldest first, or $null when nothing was ever saved.
    if (-not (Test-Path -LiteralPath $HistoryFile)) { return $null }
    , @(Import-Csv -LiteralPath $HistoryFile)
}

function Get-HistorySummary($Rows, [switch]$WithCloud) {
    # Matches and average ping per server, most played first.
    $Rows | Group-Object {
        if ($_.Type -eq 'P2P') { 'Peer-to-peer' } elseif ($WithCloud) { "$($_.Cloud) $($_.Region) $($_.Location)".Trim() } else { "$($_.Region) $($_.Location)".Trim() }
    } | ForEach-Object {
        $pings = @($_.Group | Where-Object { $_.PingMs -match '^\d+$' } | ForEach-Object { [int]$_.PingMs })
        $avg = '-'
        if ($pings.Count -gt 0) { $avg = [int][math]::Round(($pings | Measure-Object -Average).Average) }
        [pscustomobject]@{ Server = $_.Name; Matches = $_.Count; AvgPing = $avg }
    } | Sort-Object Matches -Descending
}

function Remove-MatchHistory { Remove-Item -LiteralPath $HistoryFile -Force }

Export-ModuleMember -Function Test-PktmonAvailable, Stop-PacketCapture, Find-MatchPeer, Get-RemoteCounts, Get-MatchInfo, Get-PingTarget,
    Find-CurrentMatch, Get-Quality, Invoke-LiveMonitor, Get-HistoryPath, Save-History, Get-MatchHistory, Get-HistorySummary, Remove-MatchHistory
