# UI / Console: the text version. It asks, shows and calls the layers below; it decides nothing.
# Depends on every other layer.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot '..\Core.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Localization.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Data.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Measurement.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Selection.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Game.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Firewall.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Match.psm1')

# ---------------------------------------------------------------- questions

function Clear-KeyBuffer {
    # Drop keys pressed earlier (menu choice, Enter from a previous screen...) so they
    # are not taken as the answer to the next question.
    try { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } } catch { }
}

function Read-YesNo([string]$En, [string]$Es) {
    # Only an explicit yes or no counts. An empty or unknown answer asks again.
    Clear-KeyBuffer
    while ($true) {
        $raw = Read-Host (T $En $Es)
        if ($null -eq $raw) { $raw = '' }
        $a = $raw.Trim().ToLowerInvariant()
        if ($a -match '^(y|yes|s|si)$') { return $true }
        if ($a -match '^(n|no)$') { return $false }
        Say 'Please type S (yes) or N (no) and press Enter.' 'Escribe S (si) o N (no) y pulsa Enter.' 'Yellow'
    }
}

function Read-IntSetting([string]$En, [string]$Es, [int]$Default, [int]$Min, [int]$Max) {
    # Only whole numbers inside [Min, Max] are accepted; anything else is asked again.
    while ($true) {
        $raw = Read-Host ("{0} [{1}]" -f (T $En $Es), $Default)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $Default }
        $raw = $raw.Trim()
        if ($raw -match '^\d{1,3}$') {
            $n = [int]$raw
            if ($n -ge $Min -and $n -le $Max) { return $n }
        }
        Say ("Please type a whole number between {0} and {1}." -f $Min, $Max) ("Escribe un numero entero entre {0} y {1}." -f $Min, $Max) 'Yellow'
    }
}

# ---------------------------------------------------------------- pieces of the screen

function Show-Banner {
    $lines = @(
        @{ Art = '         _...----..._';        Text = '';                                   Color = 'Cyan' },
        @{ Art = "       .'  \  __  /  '.";      Text = ')  )  )';                            Color = 'Cyan' },
        @{ Art = '      /  ---\/  \/---  \';     Text = '';                                   Color = 'Cyan' },
        @{ Art = '     |      |    |      |';    Text = "eFootball Region Lock  v$((Get-AppInfo).Version)"; Color = 'White' },
        @{ Art = '      \  ---/\__/\---  /';     Text = (T 'Play on servers close to you' 'Juega en servidores cercanos a ti'); Color = 'Gray' },
        @{ Art = "       '._ /      \ _.'";      Text = '';                                   Color = 'Cyan' },
        @{ Art = "          '--....--'";         Text = (Get-AppInfo).Credit;                              Color = 'Green' }
    )
    Write-Host ''
    foreach ($l in $lines) {
        Write-Host ($l.Art.PadRight(29)) -ForegroundColor Cyan -NoNewline
        Write-Host $l.Text -ForegroundColor $l.Color
    }
    Write-Host ('  ' + ('-' * 63)) -ForegroundColor DarkGray
    Write-Host ''
}

function Show-Footer {
    Write-Host ''
    Write-Host "  $((Get-AppInfo).Credit)" -ForegroundColor Green
    Write-Host ''
}

function Get-Stability($Jitter) {
    if ($null -eq $Jitter) { return '-' }
    if ($Jitter -le 10) { return (T 'High' 'Alta') }
    if ($Jitter -le 30) { return (T 'Medium' 'Media') }
    T 'Low' 'Baja'
}

function Show-Status {
    $rules = @(Get-ToolRules)
    if ($rules.Count -eq 0) {
        Say 'No eFootball Region Lock rules are active.' 'No hay reglas de eFootball Region Lock activas.' 'Yellow'
    } else {
        $programs = Get-RulePrograms $rules
        $addresses = Get-RuleRangeCount $rules
        Say ("Active rules: {0}  |  Blocked IP ranges: {1}" -f $rules.Count, $addresses) ("Reglas activas: {0}  |  Rangos de IP bloqueados: {1}" -f $rules.Count, $addresses) 'Green'
        Say 'Applies only to:' 'Solo se aplica a:'
        $programs | ForEach-Object { Write-Host "  $_" }
        $desc = ($rules | Select-Object -First 1).Description
        if ($desc) { Write-Host ''; Write-Host $desc }
    }

    $others = @(Get-ForeignRules)
    if ($others.Count -gt 0) {
        Write-Host ''
        Say 'Other eFootball firewall rules found (NOT created by this tool):' 'Otras reglas de firewall de eFootball (NO creadas por esta herramienta):' 'Yellow'
        $others | ForEach-Object { Write-Host ("  - {0}  [{1}, {2}]" -f $_.DisplayName, $_.Direction, $_.Action) }
    }
}

function Show-MatchCard($Info, $Stats, [int]$Packets, [int]$CaptureSeconds, [bool]$Estimated = $false) {
    $color = 'Green'
    $q = Get-Quality $Stats.Ping $Stats.Jitter $Stats.Loss
    if ($q -eq (T 'Fair' 'Regular')) { $color = 'Yellow' } elseif ($q -ne (T 'Good' 'Buena')) { $color = 'Red' }
    Write-Host ''
    Say '  Current match' '  Partido actual' 'Cyan'
    Write-Host ('  ' + ('-' * 40)) -ForegroundColor DarkGray
    Write-Host ("  {0,-11}: {1}" -f (T 'Type' 'Tipo'), $Info.TypeText)
    if ($Info.Type -eq 'Server') {
        Write-Host ("  {0,-11}: {1}" -f (T 'Cloud' 'Nube'), $Info.Cloud)
        Write-Host ("  {0,-11}: {1}" -f (T 'Region' 'Region'), $Info.Where)
    }
    if ($null -eq $Stats.Ping) {
        Write-Host ("  {0,-11}: {1}" -f 'Ping', (T 'no reply (this server ignores ping)' 'sin respuesta (este servidor ignora el ping)')) -ForegroundColor Yellow
    } else {
        Write-Host ("  {0,-11}: {1} ms   Jitter: {2} ms   {3}: {4}%" -f 'Ping', $Stats.Ping, $Stats.Jitter, (T 'Loss' 'Perdida'), $Stats.Loss) -ForegroundColor $color
        if ($Estimated) {
            Write-Host ("  {0,-11}  {1}" -f '', (T 'estimated: the game server ignores ping, so another server in the same zone was measured' 'estimado: el servidor del partido ignora el ping, asi que se midio otro servidor de la misma zona')) -ForegroundColor DarkGray
        }
    }
    Write-Host ("  {0,-11}: {1}" -f (T 'Quality' 'Calidad'), $q) -ForegroundColor $color
    Write-Host ("  {0,-11}: {1} {2}" -f (T 'Traffic' 'Trafico'), $Packets, (T "packets in $CaptureSeconds s" "paquetes en $CaptureSeconds s")) -ForegroundColor DarkGray
    if ($Info.Type -eq 'P2P') {
        Write-Host ''
        Say '  This match goes directly between players, so the firewall rules of this tool do not affect it.' `
            '  Este partido va directo entre jugadores, asi que las reglas de esta herramienta no lo afectan.' 'Yellow'
    }
}

function Show-LiveMonitor([string]$Ip, [int]$ProcessId) {
    # Throw away keys pressed before the monitor started (menu choice, Alt+Tab...),
    # otherwise they would stop the monitor on its very first second.
    Clear-KeyBuffer
    Say 'Live monitor running. Press any key to stop.' 'Monitor en vivo activo. Pulsa cualquier tecla para parar.' 'Cyan'
    Write-Host ''
    $stats = Invoke-LiveMonitor $Ip $ProcessId {
        param($Sent)
        # Ignore keys during the first 2 seconds, in case a key was still on its way.
        $stop = $false
        try { if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true); if ($Sent -ge 2) { $stop = $true } } } catch { }
        $stop
    } {
        param($Sample)
        $now = '---'; if ($null -ne $Sample.Now) { $now = "$($Sample.Now) ms" }
        $med = '-'; $jit = '-'; $q = '-'
        $s = $Sample.Stats
        if ($s) { $med = "$($s.Median) ms"; $jit = "$($s.Jitter) ms"; $q = Get-Quality $s.Median $s.Jitter $Sample.Loss }
        $line = "  Ping {0,-7} | {1} {2,-7} | Jitter {3,-6} | {4} {5,3}% | {6}" -f $now, (T 'median' 'mediana'), $med, $jit, (T 'loss' 'perdida'), $Sample.Loss, $q
        Write-Host ("`r" + $line.PadRight(95)) -NoNewline
    }
    if ($stats.NoReply) {
        Write-Host ''
        Say 'No replies for 10 seconds: the match probably ended or the server ignores ping.' `
            'Sin respuesta durante 10 segundos: probablemente termino el partido o el servidor ignora el ping.' 'Yellow'
    }
    Write-Host ''
    $stats
}

function Show-History {
    $HistoryFile = Get-HistoryPath
    $rows = Get-MatchHistory
    if ($null -eq $rows) {
        Say 'No matches saved yet. Use "Check current match" or "Live monitor" during a match.' `
            'Todavia no hay partidos guardados. Usa "Revisar partido actual" o "Monitor en vivo" durante un partido.' 'Yellow'
        return
    }
    Say ("Last matches (saved in {0}):" -f $HistoryFile) ("Ultimos partidos (guardados en {0}):" -f $HistoryFile) 'Cyan'
    $rows | Select-Object -Last 20 |
        Format-Table @{ Label = (T 'Date' 'Fecha'); Expression = { $_.Date } },
                     @{ Label = (T 'Type' 'Tipo'); Expression = { $_.Type } },
                     @{ Label = (T 'Cloud' 'Nube'); Expression = { $_.Cloud } },
                     @{ Label = (T 'Region' 'Region'); Expression = { $_.Region } },
                     @{ Label = (T 'City' 'Ciudad'); Expression = { $_.Location } },
                     @{ Label = 'Ping'; Expression = { $_.PingMs }; Align = 'Right' },
                     @{ Label = 'Jitter'; Expression = { $_.JitterMs }; Align = 'Right' },
                     @{ Label = (T 'Loss %' 'Perdida %'); Expression = { $_.LossPct }; Align = 'Right' },
                     @{ Label = (T 'Quality' 'Calidad'); Expression = { $_.Quality } } -AutoSize | Out-Host
    Say 'Summary by server:' 'Resumen por servidor:' 'Cyan'
    Get-HistorySummary $rows -WithCloud |
        Format-Table @{ Label = (T 'Server' 'Servidor'); Expression = { $_.Server } },
                     @{ Label = (T 'Matches' 'Partidos'); Expression = { $_.Matches }; Align = 'Right' },
                     @{ Label = (T 'Avg ping' 'Ping medio'); Expression = { $_.AvgPing }; Align = 'Right' } -AutoSize | Out-Host
}

function Invoke-ManualPick($Results, $AllowedKeys, [string[]]$AlwaysAllow) {
    # Lets the user switch regions on/off. Protected regions, regions without data and
    # AlwaysAllow regions can never be blocked, so they are shown as locked.
    $list = @($Results | Sort-Object @{ Expression = { if ($null -eq $_.Ping) { 99999 } else { $_.Ping } } })
    $keep = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($k in $AllowedKeys) { [void]$keep.Add($k) }
    while ($true) {
        Write-Host ''
        Say '  #   Keep  Cloud   Region                   City              Latency' '  #   Usar  Nube    Region                   Ciudad            Latencia' 'Cyan'
        for ($i = 0; $i -lt $list.Count; $i++) {
            $r = $list[$i]
            $key = Get-ServerKey $r
            $locked = Test-AlwaysOpen $r $AlwaysAllow
            if ($locked) { $mark = ' * ' } elseif ($keep.Contains($key)) { $mark = '[x]' } else { $mark = '[ ]' }
            $lat = '-'; if ($null -ne $r.Ping) { $lat = "$($r.Ping) ms" }
            $color = 'DarkGray'
            if ($locked) { $color = 'DarkCyan' } elseif ($keep.Contains($key)) { $color = 'Green' }
            Write-Host ("  {0,3} {1}  {2,-7} {3,-24} {4,-17} {5,8}" -f ($i + 1), $mark, $r.Provider, $r.Region, $r.Location, $lat) -ForegroundColor $color
        }
        Write-Host ''
        Say '  [x] kept   [ ] blocked   * always open (game services, no data or your list)' '  [x] se usa   [ ] bloqueada   * siempre abierta (servicios del juego, sin datos o tu lista)' 'DarkGray'
        $kept = @($list | Where-Object { $keep.Contains((Get-ServerKey $_)) })
        Say ("  Regions kept: {0}" -f $kept.Count) ("  Regiones que se usan: {0}" -f $kept.Count) 'Green'
        $raw = Read-Host (T 'Numbers to switch on/off (e.g. 3 7 12), Enter = done, Q = cancel' 'Numeros para activar/desactivar (ej. 3 7 12), Enter = listo, Q = cancelar')
        if ($null -eq $raw) { $raw = '' }
        $raw = $raw.Trim()
        if ($raw -match '^(q|Q)$') { return $null }
        if ($raw -eq '') {
            if ($kept.Count -eq 0) {
                Say 'Keep at least one region, or you will not find matches.' 'Deja al menos una region, o no encontraras partidos.' 'Yellow'
                continue
            }
            return ,$keep
        }
        foreach ($tok in ($raw -split '[\s,]+')) {
            if ($tok -notmatch '^\d{1,3}$') { Say "  Ignored: $tok" "  Ignorado: $tok" 'Yellow'; continue }
            $idx = [int]$tok - 1
            if ($idx -lt 0 -or $idx -ge $list.Count) { Say "  Out of range: $tok" "  Fuera de rango: $tok" 'Yellow'; continue }
            $r = $list[$idx]
            $key = Get-ServerKey $r
            $locked = Test-AlwaysOpen $r $AlwaysAllow
            if ($locked) { Say "  $($r.Region) is always open." "  $($r.Region) siempre esta abierta." 'Yellow'; continue }
            if ($keep.Contains($key)) { [void]$keep.Remove($key) } else { [void]$keep.Add($key) }
        }
    }
}

# ---------------------------------------------------------------- modes
# One function per mode. Each one returns the exit code; only the entry script exits.

function Test-ModeAllowed([string]$Mode) {
    $needsAdmin = @('Apply', 'Pick', 'Match', 'Monitor', 'Remove')
    if ($needsAdmin -contains $Mode -and -not (Test-Admin)) {
        Say 'This option needs administrator rights. Right-click Run.bat and choose "Run as administrator".' `
            'Esta opcion necesita permisos de administrador. Haz clic derecho en Run.bat y elige "Ejecutar como administrador".' 'Red'
        return $false
    }
    $true
}

function Invoke-StatusMode { Show-Status; Show-Footer; 0 }

function Invoke-HistoryMode { Show-History; Show-Footer; 0 }

function Invoke-RemoveMode {
    $n = Remove-ToolRules
    Say ("Removed {0} rule(s). eFootball can use every server again." -f $n) ("Se quitaron {0} regla(s). eFootball vuelve a poder usar todos los servidores." -f $n) 'Green'
    Show-Footer
    return 0
}

function Invoke-MatchMode([string]$Mode, [string]$ProcessName, [int]$CaptureSeconds) {
    # Match = one check, Monitor = live until a key is pressed.
    $match = Find-CurrentMatch $ProcessName $CaptureSeconds {
        Say 'Identifying the server with the official Google and Amazon IP lists...' 'Identificando el servidor con las listas oficiales de IP de Google y Amazon...'
    }
    if ($match.Status -eq 'NoPktmon') {
        Say 'This option needs Windows 10 version 2004 or newer (pktmon).' 'Esta opcion necesita Windows 10 version 2004 o superior (pktmon).' 'Red'
        return 1
    }
    if ($match.Status -eq 'NoTraffic') {
        Say 'No match traffic found. Run this while a match is being played (not in the menus).' `
            'No se encontro trafico de partido. Usalo mientras se juega un partido (no en los menus).' 'Yellow'
    }
    if ($match.Status -ne 'Ok') { Show-Footer; return 1 }
    $peer = $match.Peer; $info = $match.Info; $target = $match.Target

    $saved = $false
    if ($Mode -eq 'Match') {
        Say 'Measuring ping, jitter and packet loss (10 pings)...' 'Midiendo ping, jitter y perdida de paquetes (10 pings)...'
        $stats = Measure-Icmp $target.Ip 10 300
        Show-MatchCard $info $stats $peer.Packets $CaptureSeconds $target.Estimated
        $saved = Save-History $info $stats ('Check' + $match.SourceSuffix)
    } else {
        Write-Host ''
        Write-Host ("  {0}: {1}   {2}" -f (T 'Server' 'Servidor'), $info.Where, $info.TypeText) -ForegroundColor Cyan
        if ($target.Estimated) {
            Say '  The game server ignores ping: measuring another server in the same zone (estimate).' '  El servidor del partido ignora el ping: se mide otro servidor de la misma zona (estimado).' 'DarkGray'
        }
        $stats = Show-LiveMonitor $target.Ip $peer.ProcessId
        if ($stats.Sent -ge 3) {
            Show-MatchCard $info $stats $peer.Packets $CaptureSeconds $target.Estimated
            $saved = Save-History $info $stats ('Monitor' + $match.SourceSuffix)
        } else {
            Say 'The monitor stopped before it could measure anything, so nothing was saved.' `
                'El monitor se detuvo antes de poder medir, asi que no se guardo nada.' 'Yellow'
        }
    }
    Write-Host ''
    if ($saved) {
        Say 'Saved in your match history (only on this PC, without the opponent''s IP).' 'Guardado en tu historial (solo en este PC, sin la IP del rival).' 'DarkGray'
    }
    Show-Footer
    return 0
}

function Invoke-RegionMode([string]$Mode, [int]$MaxPing, [int]$MaxServers, [int]$MinServers, [string[]]$GamePath, [string[]]$AlwaysAllow,
                           [switch]$AskSettings, [switch]$Yes) {
    # Apply, DryRun and Pick: measure, choose, show and (except DryRun) create the rules.
    # --- interactive settings (Run.bat option 3): validated here, never passed through CMD
    if ($AskSettings) {
        Clear-KeyBuffer
        $MaxPing    = Read-IntSetting 'Max latency in ms (10-500)' 'Latencia maxima en ms (10-500)' $MaxPing 10 500
        $MaxServers = Read-IntSetting 'Max servers to keep, 0 = no limit (0-50)' 'Maximo de servidores, 0 = sin limite (0-50)' $MaxServers 0 50
        Write-Host ''
    }

    # --- game executable
    $game = Get-GameTargets $GamePath
    if ($game.Missing) { Say "File not found: $($game.Missing)" "No se encontro el archivo: $($game.Missing)" 'Red'; return 1 }
    if ($game.Targets.Count -eq 0) {
        Say 'eFootball was not found automatically (Steam / Xbox app).' 'No se encontro eFootball automaticamente (Steam / app de Xbox).' 'Yellow'
        Say 'Run again with: -GamePath "C:\path\to\eFootball.exe"' 'Vuelve a ejecutarlo con: -GamePath "C:\ruta\a\eFootball.exe"' 'Yellow'
        if ($Mode -ne 'DryRun') { return 1 }
    } else {
        Say 'Game found:' 'Juego encontrado:'
        $game.Exes | ForEach-Object { Write-Host "  $_" -ForegroundColor Green }
        $game.Packages | ForEach-Object { Write-Host ("  Microsoft Store: {0}" -f $_.Name) -ForegroundColor Green }
    }
    Write-Host ''

    # --- official IP lists (validated)
    Say 'Downloading official IP lists from Google and Amazon...' 'Descargando las listas oficiales de IP de Google y Amazon...'
    $lists = Get-CloudLists
    if (-not $lists) { Say 'Nothing was changed.' 'No se cambio nada.' 'Red'; return 1 }

    # --- measure
    $todo = @(Get-MeasureTargets $lists)
    $zoneCount = @($todo | Where-Object { $_.IsZone }).Count
    Say ("Measuring latency to {0} regions and {1} Amazon Local Zones, 5 samples each, several at a time (under a minute)..." -f ($todo.Count - $zoneCount), $zoneCount) `
        ("Midiendo la latencia a {0} regiones y {1} Local Zones de Amazon, 5 muestras cada una, varias a la vez (menos de un minuto)..." -f ($todo.Count - $zoneCount), $zoneCount)
    $results = Measure-AllTargets $todo {
        param($Done, $Total, $Label)
        Write-Progress -Activity 'eFootball Region Lock' -Status $Label -PercentComplete ([int](100 * $Done / $Total))
    }
    Write-Progress -Activity 'eFootball Region Lock' -Completed
    Save-Measurement $results

    # --- decide (automatic)
    $allowedKeys = Get-AutoSelection $results $MaxPing $MaxServers $MinServers

    # --- manual choice (Pick)
    $keptLabel = T 'ALLOWED (close)' 'PERMITIDO (cerca)'
    if ($Mode -eq 'Pick') {
        Write-Host ''
        Say 'Automatic suggestion is pre-selected. Switch regions on or off by number.' 'La sugerencia automatica viene marcada. Activa o desactiva regiones por numero.' 'Cyan'
        Clear-KeyBuffer
        $picked = Invoke-ManualPick $results $allowedKeys $AlwaysAllow
        if ($null -eq $picked) { Say 'Cancelled. Nothing was changed.' 'Cancelado. No se cambio nada.' 'Yellow'; return 0 }
        $allowedKeys = $picked
        $keptLabel = T 'ALLOWED (your choice)' 'PERMITIDO (tu eleccion)'
    }
    Set-Decisions $results $allowedKeys $keptLabel $AlwaysAllow

    Write-Host ''
    $results | Sort-Object @{ Expression = { if ($null -eq $_.Ping) { 99999 } else { $_.Ping } } } |
        Format-Table @{ Label = (T 'Cloud' 'Nube'); Expression = { $_.Provider } },
                     @{ Label = (T 'Region' 'Region'); Expression = { $_.Region } },
                     @{ Label = (T 'Location' 'Ubicacion'); Expression = { $_.Location } },
                     @{ Label = (T 'Latency est. (ms)' 'Latencia est. (ms)'); Expression = { if ($null -eq $_.Ping) { '-' } else { $_.Ping } }; Align = 'Right' },
                     @{ Label = 'Jitter (ms)'; Expression = { if ($null -eq $_.Jitter) { '-' } else { $_.Jitter } }; Align = 'Right' },
                     @{ Label = (T 'Stability' 'Estabilidad'); Expression = { Get-Stability $_.Jitter } },
                     @{ Label = (T 'Decision' 'Decision'); Expression = { $_.Decision } } -AutoSize | Out-Host
    Say 'Latency is the median of 5 samples to each region''s test endpoint (Local Zones: ping to a server inside the zone): an estimate, not the exact ping of a match.' `
        'La latencia es la mediana de 5 muestras al punto de prueba de cada region (Local Zones: ping a un servidor de la zona): una estimacion, no el ping exacto de un partido.' 'DarkGray'
    Write-Host ''

    $close = Get-KeptServers $results $allowedKeys
    Say 'Match servers you will keep:' 'Servidores de partido que se mantienen:' 'Green'
    $close | ForEach-Object { Write-Host ("  {0,-7} {1,-24} {2,-24} {3} ms" -f $_.Provider, $_.Region, $_.Location, $_.Ping) -ForegroundColor Green }

    # --- build the block list
    $block = Get-BlockRanges $lists $results
    $rangeList = $block.Ranges
    if ($block.Invalid -gt 0) {
        Say ("Skipped {0} malformed IP range(s) from the downloaded lists." -f $block.Invalid) ("Se ignoraron {0} rango(s) de IP mal formados en las listas descargadas." -f $block.Invalid) 'Yellow'
    }

    Write-Host ''
    Say ("Regions to block: {0}  |  IP ranges: {1}" -f $block.Regions, $rangeList.Count) `
        ("Regiones a bloquear: {0}  |  Rangos de IP: {1}" -f $block.Regions, $rangeList.Count) 'Cyan'

    if ($Mode -eq 'DryRun') {
        Write-Host ''
        Say 'Simulation only: nothing was changed.' 'Solo simulacion: no se cambio nada.' 'Yellow'
        Show-Footer
        return 0
    }

    if ($rangeList.Count -eq 0) {
        Say 'Nothing to block with these settings.' 'No hay nada que bloquear con estos ajustes.' 'Yellow'
        return 0
    }

    # --- confirm
    if (Test-GameRunning) {
        Say 'eFootball is running. Do NOT apply this during a match: stay in the menus.' `
            'eFootball esta abierto. NO lo apliques durante un partido: quedate en los menus.' 'Yellow'
    }
    if (-not $Yes) {
        if (-not (Read-YesNo 'Apply these firewall rules? (Y/N)' 'Aplicar estas reglas de firewall? (S/N)')) {
            Say 'Cancelled. Nothing was changed.' 'Cancelado. No se cambio nada.' 'Yellow'
            return 0
        }
    }

    # --- apply
    try {
        $res = Install-ToolRules $game.Targets $rangeList $close $Mode $MaxPing $MaxServers $MinServers
    } catch {
        Say "Could not create the firewall rules: $($_.Exception.Message)" "No se pudieron crear las reglas de firewall: $($_.Exception.Message)" 'Red'
        Say 'The partial changes were undone. Your previous rules (if any) were kept.' 'Se deshicieron los cambios a medias. Tus reglas anteriores (si las habia) se mantienen.' 'Yellow'
        return 1
    }
    if ($res.Replaced -gt 0) {
        Say ("Replaced {0} previous rule(s)." -f $res.Replaced) ("Se reemplazaron {0} regla(s) anteriores." -f $res.Replaced)
    }

    Write-Host ''
    Say ("Done: {0} rule(s) created (UDP and TCP), only for eFootball. Restart the game so it drops old connections." -f $res.Created) `
        ("Listo: {0} regla(s) creadas (UDP y TCP), solo para eFootball. Reinicia el juego para que corte las conexiones viejas." -f $res.Created) 'Green'
    Say 'To undo everything, run Run.bat and choose "Remove".' 'Para deshacerlo todo, abre Run.bat y elige "Quitar".' 'Green'
    Say 'Re-run it every few weeks: Google and Amazon add new IP ranges.' 'Vuelve a ejecutarlo cada pocas semanas: Google y Amazon agregan rangos nuevos.' 'Gray'
    Show-Footer
    0
}

Export-ModuleMember -Function Show-Banner, Test-ModeAllowed, Invoke-StatusMode, Invoke-HistoryMode, Invoke-RemoveMode, Invoke-MatchMode, Invoke-RegionMode
