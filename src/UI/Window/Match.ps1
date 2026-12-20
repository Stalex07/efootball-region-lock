# Window / Current match page: one check or the live monitor.

function Initialize-MatchPage {
    $script:pageMatch = New-Object Windows.Forms.Panel
    $pageMatch.Dock = 'Fill'; $pageMatch.Visible = $false

    $script:matchBar = New-Object Windows.Forms.FlowLayoutPanel
    $matchBar.Dock = 'Top'; $matchBar.Height = 44; $matchBar.Padding = New-Object Windows.Forms.Padding(0, 4, 0, 0)
    $script:btnCheck = New-Button (T 'Check current match' 'Revisar partido actual') $Col.Accent
    $script:btnMonitor = New-Button (T 'Live monitor' 'Monitor en vivo') $Col.Panel $Col.Text
    $matchBar.Controls.AddRange(@($btnCheck, $btnMonitor))

    $script:matchHint = New-Label (T 'Use it while a match is being played (not in the menus). It only reads packet headers and sends normal pings.' `
                              'Usalo mientras se juega un partido (no en los menus). Solo lee cabeceras de paquetes y hace pings normales.') $FontBase $Col.Dim
    $matchHint.Dock = 'Top'; $matchHint.AutoSize = $false; $matchHint.Height = 30; $matchHint.TextAlign = 'MiddleLeft'

    $script:card = New-Object Windows.Forms.TableLayoutPanel
    $card.Dock = 'Top'; $card.Height = 300; $card.BackColor = $Col.Panel; $card.Padding = New-Object Windows.Forms.Padding(22, 18, 22, 18)
    $card.ColumnCount = 2
    [void]$card.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Absolute', 150)))
    [void]$card.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
    $script:cardValues = @{}
    $script:cardNames = @{}
    foreach ($k in @(
            @('Type', (T 'Type' 'Tipo')), @('Cloud', (T 'Cloud' 'Nube')), @('Where', (T 'Region' 'Region')),
            @('Ping', 'Ping'), @('Jitter', 'Jitter'), @('Loss', (T 'Packet loss' 'Perdida')), @('Quality', (T 'Quality' 'Calidad')))) {
        $name = New-Label $k[1] $FontBase $Col.Dim
        $cardNames[$k[0]] = $name
        $val = New-Label '-' $FontBold $Col.Text
        if ($k[0] -eq 'Ping') { $val.Font = $FontBig }
        $card.Controls.Add($name); $card.Controls.Add($val)
        $cardValues[$k[0]] = $val
    }
    $script:matchNote = New-Label '' $FontBase $Col.Yellow
    $matchNote.Dock = 'Top'; $matchNote.AutoSize = $false; $matchNote.Height = 60; $matchNote.TextAlign = 'MiddleLeft'

    $pageMatch.Controls.Add($matchNote)
    $pageMatch.Controls.Add($card)
    $pageMatch.Controls.Add($matchHint)
    $pageMatch.Controls.Add($matchBar)

    $btnCheck.add_Click({ Invoke-Check })
    $btnMonitor.add_Click({ Switch-Monitor })
}

function Set-Card($Info, $Stats, [bool]$Estimated = $false) {
    foreach ($v in $cardValues.Values) { $v.Text = '-'; $v.ForeColor = $Col.Text }
    $cardNames.Ping.Text = $(if ($Estimated) { T 'Ping (estimated)' 'Ping (estimado)' } else { 'Ping' })
    if (-not $Info) { return }
    $cardValues.Type.Text = $Info.TypeText
    $cardValues.Cloud.Text = $Info.Cloud
    $cardValues.Where.Text = $Info.Where
    if ($Stats) {
        $q = Get-Quality $Stats.Ping $Stats.Jitter $Stats.Loss
        $color = $Col.Green
        if ($q -eq (T 'Fair' 'Regular')) { $color = $Col.Yellow } elseif ($q -ne (T 'Good' 'Buena')) { $color = $Col.Red }
        if ($null -eq $Stats.Ping) {
            $cardValues.Ping.Text = (T 'no reply' 'sin respuesta'); $cardValues.Ping.ForeColor = $Col.Yellow
        } else {
            $now = ''; if ($Stats.PSObject.Properties['Now'] -and $null -ne $Stats.Now) { $now = (T "   (now {0} ms)" "   (ahora {0} ms)") -f $Stats.Now }
            $cardValues.Ping.Text = "$($Stats.Ping) ms$now"; $cardValues.Ping.ForeColor = $color
            $cardValues.Jitter.Text = "$($Stats.Jitter) ms"
        }
        $cardValues.Loss.Text = "$($Stats.Loss) %"
        $cardValues.Quality.Text = $q; $cardValues.Quality.ForeColor = $color
    }
}

function Show-EstimatedNote {
    $matchNote.ForeColor = $Col.Dim
    $matchNote.Text = (T 'The game server ignores ping, so another server in the same zone was measured: same place and route, a close estimate.' 'El servidor del partido ignora el ping, asi que se midio otro servidor de la misma zona: mismo lugar y misma ruta, una estimacion cercana.')
}

function Show-MatchProblem($r, $err, $msgs) {
    $text = ''
    if ($err) { $text = $err.Message }
    elseif ($r -and $r.Match.Status -eq 'NoPktmon') { $text = T 'This option needs Windows 10 version 2004 or newer (pktmon).' 'Esta opcion necesita Windows 10 version 2004 o superior (pktmon).' }
    elseif ($r -and $r.Match.Status -eq 'NoTraffic') { $text = T 'No match traffic found. Use it while a match is being played (not in the menus).' 'No se encontro trafico de partido. Usalo mientras se juega un partido (no en los menus).' }
    elseif ($msgs.Count -gt 0) { $text = $msgs[$msgs.Count - 1] }
    $matchNote.ForeColor = $Col.Yellow
    $matchNote.Text = $text
    $statusText.Text = ''
}

function Invoke-Check {
    $State.MatchJob = $true
    Set-Card $null $null
    $matchNote.Text = ''
    Set-Busy $true ((T 'Looking at {0} seconds of the game''s traffic, then 10 pings...' 'Observando {0} segundos del trafico del juego y luego 10 pings...') -f $Settings.CaptureSeconds)
    Start-Work -Params @{ ProcessName = $Settings.ProcessName; CaptureSeconds = $Settings.CaptureSeconds } -Work {
        $match = Find-CurrentMatch $ProcessName $CaptureSeconds
        if ($match.Status -ne 'Ok') { return [pscustomobject]@{ Match = $match } }
        $stats = Measure-Icmp $match.Target.Ip 10 300
        $saved = Save-History $match.Info $stats ('Check' + $match.SourceSuffix)
        [pscustomobject]@{ Match = $match; Stats = $stats; Saved = $saved }
    } -OnDone {
        param($r, $err, $msgs)
        $State.MatchJob = $false
        Set-Busy $false
        if ($err -or -not $r -or $r.Match.Status -ne 'Ok') { Show-MatchProblem $r $err $msgs; return }
        Set-Card $r.Match.Info $r.Stats $r.Match.Target.Estimated
        if ($r.Match.Target.Estimated) { Show-EstimatedNote }
        $statusText.Text = (T 'Saved in your match history (only on this PC, without the opponent''s IP).' 'Guardado en tu historial (solo en este PC, sin la IP del rival).')
        if ($r.Match.Info.Type -eq 'P2P') {
            $matchNote.ForeColor = $Col.Yellow
            $matchNote.Text = (T 'This match goes directly between players, so the firewall rules of this tool do not affect it.' 'Este partido va directo entre jugadores, asi que las reglas de esta herramienta no lo afectan.')
        }
    }
}

function Switch-Monitor {
    if ($State.Monitoring) { $Sync.StopMonitor = $true; $btnMonitor.Enabled = $false; return }
    Set-Card $null $null
    $matchNote.Text = ''
    $Sync.StopMonitor = $false; $Sync.Monitor = $null
    $State.Monitoring = $true; $State.MatchJob = $true
    $btnMonitor.Text = (T 'Stop monitor' 'Detener monitor'); Set-ButtonColors $btnMonitor $Col.Red $Col.Back
    Set-Busy $true ((T 'Looking at {0} seconds of the game''s traffic...' 'Observando {0} segundos del trafico del juego...') -f $Settings.CaptureSeconds)
    $btnMonitor.Enabled = $true
    Start-Work -Params @{ ProcessName = $Settings.ProcessName; CaptureSeconds = $Settings.CaptureSeconds } -Work {
        $match = Find-CurrentMatch $ProcessName $CaptureSeconds
        if ($match.Status -ne 'Ok') { return [pscustomobject]@{ Match = $match } }
        $Sync.Monitor = @{ Info = $match.Info; Stats = $null; Estimated = $match.Target.Estimated }
        $stats = Invoke-LiveMonitor $match.Target.Ip $match.Peer.ProcessId { $Sync.StopMonitor } {
            param($Sample)
            if (-not $Sample.Stats) { return }
            $Sync.Monitor = @{ Info = $match.Info; Estimated = $match.Target.Estimated
                               Stats = [pscustomobject]@{ Ping = $Sample.Stats.Median; Jitter = $Sample.Stats.Jitter; Loss = $Sample.Loss; Now = $Sample.Now } }
        }
        $saved = $false
        if ($stats.Sent -ge 3) { $saved = Save-History $match.Info $stats ('Monitor' + $match.SourceSuffix) }
        [pscustomobject]@{ Match = $match; Stats = $stats; Saved = $saved }
    } -OnDone {
        param($r, $err, $msgs)
        $State.Monitoring = $false; $State.MatchJob = $false
        $Sync.Monitor = $null
        $btnMonitor.Text = (T 'Live monitor' 'Monitor en vivo'); Set-ButtonColors $btnMonitor $Col.Panel $Col.Text
        Set-Busy $false
        if ($err -or -not $r -or $r.Match.Status -ne 'Ok') { Show-MatchProblem $r $err $msgs; return }
        Set-Card $r.Match.Info $r.Stats $r.Match.Target.Estimated
        if ($r.Match.Target.Estimated) { Show-EstimatedNote }
        if ($r.Stats.NoReply) { $matchNote.ForeColor = $Col.Yellow; $matchNote.Text = (T 'No replies for 10 seconds: the match probably ended or the server ignores ping.' 'Sin respuesta durante 10 segundos: probablemente termino el partido o el servidor ignora el ping.') }
        if ($r.Saved) { $statusText.Text = (T 'Monitor stopped. Saved in your match history (only on this PC, without the opponent''s IP).' 'Monitor detenido. Guardado en tu historial (solo en este PC, sin la IP del rival).') }
        else { $statusText.Text = (T 'The monitor stopped before it could measure anything, so nothing was saved.' 'El monitor se detuvo antes de poder medir, asi que no se guardo nada.') }
    }
}

function Update-LiveMonitor {
    # Called by the timer: shows the last sample left by the background job.
    $m = $Sync.Monitor
    if ($State.Monitoring -and $m) {
        Set-Card $m.Info $m.Stats ([bool]$m.Estimated)
        if ($m.Estimated) { Show-EstimatedNote }
        $statusText.Text = (T 'Live monitor running (1 ping per second). Press "Stop monitor" when you are done.' 'Monitor en vivo activo (1 ping por segundo). Pulsa "Detener monitor" cuando termines.')
    }
}
