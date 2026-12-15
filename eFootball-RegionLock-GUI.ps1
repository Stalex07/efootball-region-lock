#Requires -Version 5.1
<#
.SYNOPSIS
    eFootball Region Lock - window (graphical interface). Powered by @mrstalex.

.DESCRIPTION
    A simple window on top of eFootball-RegionLock.ps1. It uses exactly the same functions
    (measurement, selection, firewall rules, match tools), loaded with -Mode Library, so the
    window and the console always behave the same way.

    Run.bat opens this window with administrator rights. Run-Console.bat opens the classic menu.
#>
[CmdletBinding()]
param(
    [ValidateSet('auto', 'en', 'es')]
    [string]$Lang = 'auto',

    # Build the window without showing it (used for automated checks).
    [switch]$NoShow
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

# The window is started without a console, so any unexpected error is shown in a message box.
trap {
    [void][Windows.Forms.MessageBox]::Show("Unexpected error / Error inesperado:`n`n$($_.Exception.Message)", 'eFootball Region Lock', 'OK', 'Error')
    break
}

$EnginePath = Join-Path $PSScriptRoot 'eFootball-RegionLock.ps1'
if (-not (Test-Path -LiteralPath $EnginePath)) {
    [void][Windows.Forms.MessageBox]::Show("eFootball-RegionLock.ps1 was not found next to this file.`n`nNo se encontro eFootball-RegionLock.ps1 junto a este archivo.", 'eFootball Region Lock', 'OK', 'Error')
    exit 1
}
$UiLang = $Lang
. $EnginePath -Mode Library -Lang $UiLang
$IsAdmin = Test-Admin

# ---------------------------------------------------------------- look

function C([string]$Hex) { [Drawing.ColorTranslator]::FromHtml($Hex) }
$Col = @{
    Back = C '#0d1117'; Panel = C '#161b22'; Line = C '#30363d'; Text = C '#e6edf3'; Dim = C '#8b949e'
    Accent = C '#22d3ee'; AccentDark = C '#0e7490'; Green = C '#3fb950'; Red = C '#f85149'; Yellow = C '#d29922'
    RowAlt = C '#11161d'; Select = C '#1f2a37'
}
$FontBase  = New-Object Drawing.Font('Segoe UI', 9.5)
$FontBold  = New-Object Drawing.Font('Segoe UI', 9.5, [Drawing.FontStyle]::Bold)
$FontTitle = New-Object Drawing.Font('Segoe UI Semibold', 16)
$FontBig   = New-Object Drawing.Font('Segoe UI Semibold', 20)
$FontSmall = New-Object Drawing.Font('Segoe UI', 8.5)

function New-Label([string]$Text, $Font = $FontBase, $Color = $Col.Text) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $Text; $l.Font = $Font; $l.ForeColor = $Color; $l.AutoSize = $true; $l.BackColor = [Drawing.Color]::Transparent
    $l.Margin = New-Object Windows.Forms.Padding(0, 6, 8, 0)
    $l
}

function New-Button([string]$Text, $BackColor, $ForeColor = $Col.Back, [int]$Width = 0) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $Text; $b.Font = $FontBold; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $BackColor; $b.ForeColor = $ForeColor; $b.Cursor = [Windows.Forms.Cursors]::Hand
    $b.AutoSize = $true; $b.AutoSizeMode = 'GrowAndShrink'; $b.Padding = New-Object Windows.Forms.Padding(12, 5, 12, 5)
    $b.Margin = New-Object Windows.Forms.Padding(0, 0, 8, 0)
    $b.Tag = @{ Back = $BackColor; Fore = $ForeColor }
    $b.add_EnabledChanged({ param($s) Set-ButtonLook $s })
    if ($Width -gt 0) { $b.AutoSize = $false; $b.Width = $Width; $b.Height = 34 }
    $b
}

function Set-ButtonLook($Button) {
    # Flat buttons keep their colour when disabled, so paint them grey to make it obvious.
    if ($Button.Enabled) { $Button.BackColor = $Button.Tag.Back; $Button.ForeColor = $Button.Tag.Fore }
    else { $Button.BackColor = $Col.Panel; $Button.ForeColor = C '#484f58' }
}

function Set-ButtonColors($Button, $Back, $Fore) {
    $Button.Tag = @{ Back = $Back; Fore = $Fore }
    Set-ButtonLook $Button
}

function New-Number([int]$Min, [int]$Max, [int]$Value) {
    $n = New-Object Windows.Forms.NumericUpDown
    $n.Minimum = $Min; $n.Maximum = $Max; $n.Value = $Value; $n.Width = 64
    $n.BackColor = $Col.Panel; $n.ForeColor = $Col.Text; $n.BorderStyle = 'FixedSingle'; $n.Font = $FontBase
    $n.Margin = New-Object Windows.Forms.Padding(0, 3, 14, 0)
    $n
}

function New-Grid {
    $g = New-Object Windows.Forms.DataGridView
    $g.Dock = 'Fill'; $g.BackgroundColor = $Col.Back; $g.BorderStyle = 'None'; $g.GridColor = $Col.Line
    $g.EnableHeadersVisualStyles = $false; $g.RowHeadersVisible = $false; $g.AllowUserToAddRows = $false
    $g.AllowUserToDeleteRows = $false; $g.AllowUserToResizeRows = $false; $g.SelectionMode = 'FullRowSelect'
    $g.MultiSelect = $false; $g.AutoSizeColumnsMode = 'Fill'; $g.CellBorderStyle = 'SingleHorizontal'
    $g.ColumnHeadersBorderStyle = 'None'; $g.ColumnHeadersHeight = 34; $g.ColumnHeadersHeightSizeMode = 'DisableResizing'
    $g.ColumnHeadersDefaultCellStyle.BackColor = $Col.Panel; $g.ColumnHeadersDefaultCellStyle.ForeColor = $Col.Dim
    $g.ColumnHeadersDefaultCellStyle.Font = $FontBold; $g.ColumnHeadersDefaultCellStyle.SelectionBackColor = $Col.Panel
    $g.DefaultCellStyle.BackColor = $Col.Back; $g.DefaultCellStyle.ForeColor = $Col.Text; $g.DefaultCellStyle.Font = $FontBase
    $g.DefaultCellStyle.SelectionBackColor = $Col.Select; $g.DefaultCellStyle.SelectionForeColor = $Col.Text
    $g.AlternatingRowsDefaultCellStyle.BackColor = $Col.RowAlt
    $g.RowTemplate.Height = 28
    $g
}

function Add-Column($Grid, [string]$Name, [string]$Header, [int]$Weight, [string]$Align = 'MiddleLeft') {
    $c = New-Object Windows.Forms.DataGridViewTextBoxColumn
    $c.Name = $Name; $c.HeaderText = $Header; $c.FillWeight = $Weight; $c.ReadOnly = $true
    $c.SortMode = 'NotSortable'; $c.DefaultCellStyle.Alignment = $Align
    [void]$Grid.Columns.Add($c)
}

# ---------------------------------------------------------------- background work
# Measuring takes minutes, so every slow task runs in its own runspace that loads the same
# engine. A timer picks up the result, so the window never freezes.

$Sync = [hashtable]::Synchronized(@{ Progress = $null; Monitor = $null; StopMonitor = $false })
$State = @{ Jobs = New-Object System.Collections.ArrayList; Busy = $false; Lists = $null; Results = $null; Game = $null; Monitoring = $false }

function Start-Work([scriptblock]$Work, [hashtable]$Params, [scriptblock]$OnDone) {
    $rs = [RunspaceFactory]::CreateRunspace()
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sync', $Sync)
    $rs.SessionStateProxy.SetVariable('EnginePath', $EnginePath)
    $rs.SessionStateProxy.SetVariable('UiLang', $UiLang)
    $rs.SessionStateProxy.SetVariable('WorkParams', $Params)
    $ps = [PowerShell]::Create()
    $ps.Runspace = $rs
    $script = ". `$EnginePath -Mode Library -Lang `$UiLang`n" +
              "foreach (`$k in @(`$WorkParams.Keys)) { Set-Variable -Name `$k -Value `$WorkParams[`$k] }`n" +
              $Work.ToString()
    [void]$ps.AddScript($script)
    $handle = $ps.BeginInvoke()
    [void]$State.Jobs.Add(@{ Ps = $ps; Rs = $rs; Handle = $handle; OnDone = $OnDone })
}

function Get-WorkMessages($Ps) {
    # Text the engine wrote with Say / Write-Host, to explain why something stopped.
    @($Ps.Streams.Information | ForEach-Object { "$($_.MessageData)".Trim() } | Where-Object { $_ })
}

function Complete-Jobs {
    foreach ($job in @($State.Jobs)) {
        if (-not $job.Handle.IsCompleted) { continue }
        [void]$State.Jobs.Remove($job)
        $out = $null; $err = $null
        try { $out = $job.Ps.EndInvoke($job.Handle) } catch { $err = $_.Exception.InnerException; if (-not $err) { $err = $_.Exception } }
        if (-not $err -and $job.Ps.Streams.Error.Count -gt 0 -and -not $out) { $err = $job.Ps.Streams.Error[0].Exception }
        $msgs = Get-WorkMessages $job.Ps
        $job.Ps.Dispose(); $job.Rs.Dispose()
        $result = $null
        if ($out -and $out.Count -gt 0) { $result = $out[$out.Count - 1] }
        try { & $job.OnDone $result $err $msgs } catch { Show-Error $_.Exception.Message }
    }
}

function Show-Error([string]$Text) {
    [void][Windows.Forms.MessageBox]::Show($Text, 'eFootball Region Lock', 'OK', 'Error')
}

function Set-Busy([bool]$Busy, [string]$Text = '') {
    $State.Busy = $Busy
    $progress.Visible = $Busy
    if ($Busy) { $progress.Style = 'Marquee'; $statusText.Text = $Text }
    foreach ($b in $btnMeasure, $btnApply, $btnRemove, $btnCheck, $btnAuto) { $b.Enabled = -not $Busy }
    if (-not $Busy) { Update-Buttons }
}

# ---------------------------------------------------------------- window

$form = New-Object Windows.Forms.Form
$form.Text = "eFootball Region Lock v$ToolVersion"
$form.StartPosition = 'CenterScreen'
$form.AutoScaleMode = 'Dpi'
$form.ClientSize = New-Object Drawing.Size(1000, 660)
$form.MinimumSize = New-Object Drawing.Size(860, 560)
$form.BackColor = $Col.Back; $form.ForeColor = $Col.Text; $form.Font = $FontBase
try { $form.Icon = [Drawing.Icon]::ExtractAssociatedIcon((Get-Process -Id $PID).Path) } catch { }

# header
$header = New-Object Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 74; $header.BackColor = $Col.Panel; $header.Padding = New-Object Windows.Forms.Padding(18, 10, 18, 8)
$title = New-Label 'eFootball Region Lock' $FontTitle
$title.Location = New-Object Drawing.Point(18, 10); $title.Margin = New-Object Windows.Forms.Padding(0)
$subtitle = New-Label ("v{0}  ·  {1}" -f $ToolVersion, (T 'Play on servers close to you' 'Juega en servidores cercanos a ti')) $FontBase $Col.Dim
$subtitle.Location = New-Object Drawing.Point(20, 44)
$headerRight = New-Object Windows.Forms.Panel
$headerRight.Dock = 'Right'; $headerRight.Width = 460; $headerRight.BackColor = $Col.Panel
$rulesPill = New-Label (T 'Checking rules...' 'Revisando reglas...') $FontBold $Col.Dim
$rulesPill.AutoSize = $false; $rulesPill.Dock = 'Top'; $rulesPill.Height = 28; $rulesPill.TextAlign = 'MiddleRight'
$creditLink = New-Object Windows.Forms.LinkLabel
$creditLink.Text = $Credit; $creditLink.Font = $FontSmall; $creditLink.LinkColor = $Col.Green; $creditLink.ActiveLinkColor = $Col.Accent
$creditLink.AutoSize = $false; $creditLink.Dock = 'Top'; $creditLink.Height = 24; $creditLink.TextAlign = 'MiddleRight'
$creditLink.add_LinkClicked({ Start-Process 'https://www.instagram.com/mrstalex/' })
$headerRight.Controls.Add($creditLink)
$headerRight.Controls.Add($rulesPill)
$header.Controls.AddRange(@($headerRight, $title, $subtitle))

# navigation
$nav = New-Object Windows.Forms.FlowLayoutPanel
$nav.Dock = 'Top'; $nav.Height = 46; $nav.BackColor = $Col.Back; $nav.Padding = New-Object Windows.Forms.Padding(14, 8, 14, 0)
$navServers = New-Button (T 'Servers' 'Servidores') $Col.Panel $Col.Text 150
$navMatch   = New-Button (T 'Current match' 'Partido actual') $Col.Panel $Col.Text 150
$navHistory = New-Button (T 'History' 'Historial') $Col.Panel $Col.Text 150
$nav.Controls.AddRange(@($navServers, $navMatch, $navHistory))

# status bar
$statusBar = New-Object Windows.Forms.Panel
$statusBar.Dock = 'Bottom'; $statusBar.Height = 34; $statusBar.BackColor = $Col.Panel; $statusBar.Padding = New-Object Windows.Forms.Padding(14, 0, 14, 0)
$statusText = New-Label '' $FontBase $Col.Dim
$statusText.AutoSize = $false; $statusText.Dock = 'Fill'; $statusText.TextAlign = 'MiddleLeft'; $statusText.Margin = New-Object Windows.Forms.Padding(0)
$progress = New-Object Windows.Forms.ProgressBar
$progress.Dock = 'Right'; $progress.Width = 260; $progress.Visible = $false
$progressWrap = New-Object Windows.Forms.Panel
$progressWrap.Dock = 'Right'; $progressWrap.Width = 260; $progressWrap.Padding = New-Object Windows.Forms.Padding(0, 9, 0, 9)
$progressWrap.Controls.Add($progress)
$statusBar.Controls.AddRange(@($statusText, $progressWrap))

$body = New-Object Windows.Forms.Panel
$body.Dock = 'Fill'; $body.Padding = New-Object Windows.Forms.Padding(14, 6, 14, 10)

# ---------------------------------------------------------------- page: servers

$pageServers = New-Object Windows.Forms.Panel
$pageServers.Dock = 'Fill'

$toolbar = New-Object Windows.Forms.FlowLayoutPanel
$toolbar.Dock = 'Top'; $toolbar.Height = 44; $toolbar.WrapContents = $false; $toolbar.Padding = New-Object Windows.Forms.Padding(0, 4, 0, 0)
$btnMeasure = New-Button (T '1. Measure servers' '1. Medir servidores') $Col.Accent
$lblPing = New-Label (T 'Max ping (ms)' 'Ping maximo (ms)') $FontBase $Col.Dim
$lblPing.Margin = New-Object Windows.Forms.Padding(14, 8, 6, 0)
$numPing = New-Number 10 500 $MaxPing
$lblCount = New-Label (T 'Max servers' 'Max. servidores') $FontBase $Col.Dim
$lblCount.Margin = New-Object Windows.Forms.Padding(0, 8, 6, 0)
$numCount = New-Number 0 50 $MaxServers
$btnAuto = New-Button (T 'Automatic choice' 'Eleccion automatica') $Col.Panel $Col.Text
$btnApply = New-Button (T '2. Apply' '2. Aplicar') $Col.Green
$btnRemove = New-Button (T 'Remove rules' 'Quitar reglas') $Col.Panel $Col.Red
$toolbar.Controls.AddRange(@($btnMeasure, $lblPing, $numPing, $lblCount, $numCount, $btnAuto, $btnApply, $btnRemove))

$hint = New-Label '' $FontBase $Col.Dim
$hint.Dock = 'Top'; $hint.AutoSize = $false; $hint.Height = 30; $hint.TextAlign = 'MiddleLeft'

$grid = New-Grid
$colUse = New-Object Windows.Forms.DataGridViewCheckBoxColumn
$colUse.Name = 'Use'; $colUse.HeaderText = (T 'Keep' 'Usar'); $colUse.FillWeight = 7; $colUse.SortMode = 'NotSortable'
[void]$grid.Columns.Add($colUse)
Add-Column $grid 'Cloud' (T 'Cloud' 'Nube') 10
Add-Column $grid 'Region' (T 'Region' 'Region') 22
Add-Column $grid 'City' (T 'City' 'Ciudad') 20
Add-Column $grid 'Ping' (T 'Ping (ms)' 'Ping (ms)') 9 'MiddleRight'
Add-Column $grid 'Jitter' 'Jitter (ms)' 9 'MiddleRight'
Add-Column $grid 'State' (T 'Status' 'Estado') 23

$summary = New-Label '' $FontBold $Col.Text
$summary.Dock = 'Bottom'; $summary.AutoSize = $false; $summary.Height = 30; $summary.TextAlign = 'MiddleLeft'

$pageServers.Controls.Add($grid)
$pageServers.Controls.Add($summary)
$pageServers.Controls.Add($hint)
$pageServers.Controls.Add($toolbar)

# ---------------------------------------------------------------- page: current match

$pageMatch = New-Object Windows.Forms.Panel
$pageMatch.Dock = 'Fill'; $pageMatch.Visible = $false

$matchBar = New-Object Windows.Forms.FlowLayoutPanel
$matchBar.Dock = 'Top'; $matchBar.Height = 44; $matchBar.Padding = New-Object Windows.Forms.Padding(0, 4, 0, 0)
$btnCheck = New-Button (T 'Check current match' 'Revisar partido actual') $Col.Accent
$btnMonitor = New-Button (T 'Live monitor' 'Monitor en vivo') $Col.Panel $Col.Text
$matchBar.Controls.AddRange(@($btnCheck, $btnMonitor))

$matchHint = New-Label (T 'Use it while a match is being played (not in the menus). It only reads packet headers and sends normal pings.' `
                          'Usalo mientras se juega un partido (no en los menus). Solo lee cabeceras de paquetes y hace pings normales.') $FontBase $Col.Dim
$matchHint.Dock = 'Top'; $matchHint.AutoSize = $false; $matchHint.Height = 30; $matchHint.TextAlign = 'MiddleLeft'

$card = New-Object Windows.Forms.TableLayoutPanel
$card.Dock = 'Top'; $card.Height = 300; $card.BackColor = $Col.Panel; $card.Padding = New-Object Windows.Forms.Padding(22, 18, 22, 18)
$card.ColumnCount = 2
[void]$card.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Absolute', 150)))
[void]$card.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
$cardValues = @{}
$cardNames = @{}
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
$matchNote = New-Label '' $FontBase $Col.Yellow
$matchNote.Dock = 'Top'; $matchNote.AutoSize = $false; $matchNote.Height = 60; $matchNote.TextAlign = 'MiddleLeft'

$pageMatch.Controls.Add($matchNote)
$pageMatch.Controls.Add($card)
$pageMatch.Controls.Add($matchHint)
$pageMatch.Controls.Add($matchBar)

# ---------------------------------------------------------------- page: history

$pageHistory = New-Object Windows.Forms.Panel
$pageHistory.Dock = 'Fill'; $pageHistory.Visible = $false
$histBar = New-Object Windows.Forms.FlowLayoutPanel
$histBar.Dock = 'Top'; $histBar.Height = 44; $histBar.Padding = New-Object Windows.Forms.Padding(0, 4, 0, 0)
$btnHistRefresh = New-Button (T 'Refresh' 'Actualizar') $Col.Panel $Col.Text
$btnHistFolder = New-Button (T 'Open folder' 'Abrir carpeta') $Col.Panel $Col.Text
$btnHistClear = New-Button (T 'Delete history' 'Borrar historial') $Col.Panel $Col.Red
$histBar.Controls.AddRange(@($btnHistRefresh, $btnHistFolder, $btnHistClear))
$histGrid = New-Grid
Add-Column $histGrid 'Date' (T 'Date' 'Fecha') 16
Add-Column $histGrid 'Type' (T 'Type' 'Tipo') 9
Add-Column $histGrid 'Cloud' (T 'Cloud' 'Nube') 12
Add-Column $histGrid 'Region' (T 'Region' 'Region') 20
Add-Column $histGrid 'City' (T 'City' 'Ciudad') 16
Add-Column $histGrid 'Ping' 'Ping' 8 'MiddleRight'
Add-Column $histGrid 'Jitter' 'Jitter' 8 'MiddleRight'
Add-Column $histGrid 'Loss' (T 'Loss %' 'Perdida %') 9 'MiddleRight'
Add-Column $histGrid 'Quality' (T 'Quality' 'Calidad') 10
$histSummary = New-Label '' $FontBase $Col.Dim
$histSummary.Dock = 'Bottom'; $histSummary.AutoSize = $false; $histSummary.Height = 60; $histSummary.TextAlign = 'TopLeft'
$pageHistory.Controls.Add($histGrid)
$pageHistory.Controls.Add($histSummary)
$pageHistory.Controls.Add($histBar)

$body.Controls.AddRange(@($pageServers, $pageMatch, $pageHistory))
$form.Controls.Add($body)
$form.Controls.Add($statusBar)
$form.Controls.Add($nav)
$form.Controls.Add($header)

# ---------------------------------------------------------------- behaviour: navigation

function Show-Page([string]$Name) {
    $pageServers.Visible = ($Name -eq 'Servers')
    $pageMatch.Visible = ($Name -eq 'Match')
    $pageHistory.Visible = ($Name -eq 'History')
    foreach ($p in @(@($navServers, 'Servers'), @($navMatch, 'Match'), @($navHistory, 'History'))) {
        if ($p[1] -eq $Name) { Set-ButtonColors $p[0] $Col.AccentDark $Col.Text }
        else { Set-ButtonColors $p[0] $Col.Panel $Col.Dim }
    }
    if ($Name -eq 'History') { Update-History }
}
$navServers.add_Click({ Show-Page 'Servers' })
$navMatch.add_Click({ Show-Page 'Match' })
$navHistory.add_Click({ Show-Page 'History' })

# ---------------------------------------------------------------- behaviour: rules status

function Update-RulesStatus {
    Start-Work -Params @{} -Work {
        $rules = Get-ToolRules
        $addresses = 0
        if ($rules.Count -gt 0) { foreach ($af in ($rules | Get-NetFirewallAddressFilter)) { $addresses += @($af.RemoteAddress).Count } }
        [pscustomobject]@{ Rules = $rules.Count; Ranges = $addresses }
    } -OnDone {
        param($r, $err, $msgs)
        if ($err -or -not $r) { $rulesPill.Text = (T 'Rules: unknown' 'Reglas: desconocido'); $rulesPill.ForeColor = $Col.Dim; return }
        $State.RuleCount = $r.Rules
        if ($r.Rules -gt 0) {
            $rulesPill.Text = (T ("ACTIVE: {0} rules, {1} IP ranges blocked" -f $r.Rules, $r.Ranges) ("ACTIVO: {0} reglas, {1} rangos de IP bloqueados" -f $r.Rules, $r.Ranges))
            $rulesPill.ForeColor = $Col.Green
        } else {
            $rulesPill.Text = (T 'No rules active: every server is allowed' 'Sin reglas activas: se permiten todos los servidores')
            $rulesPill.ForeColor = $Col.Dim
        }
        Update-Buttons
    }
}

# ---------------------------------------------------------------- behaviour: servers

function Get-RowKey($Row) { "$($Row.Provider)/$($Row.Region)" }

function Get-SelectedKeys {
    $keys = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($gr in $grid.Rows) {
        $r = $gr.Tag
        if ($gr.Cells['Use'].Value -eq $true -and -not (Test-AlwaysOpen $r)) { [void]$keys.Add((Get-RowKey $r)) }
    }
    ,$keys
}

function Update-Rows {
    # Paint every row from its checkbox: kept, blocked or always open.
    if (-not $State.Results) { return }
    $keys = Get-SelectedKeys
    Set-Decisions $State.Results $keys (T 'Kept' 'Se usa')
    $kept = 0; $blocked = 0
    foreach ($gr in $grid.Rows) {
        $r = $gr.Tag
        $cell = $gr.Cells['State']
        if (Test-AlwaysOpen $r) {
            $why = T 'Always open' 'Siempre abierta'
            if ($null -eq $r.Ping) { $why = T 'Always open (no reply)' 'Siempre abierta (no responde)' }
            elseif ($r.Provider -eq 'Amazon' -and $ProtectedAws -contains $r.Region) { $why = T 'Always open (game services)' 'Siempre abierta (servicios del juego)' }
            $cell.Value = $why
            $gr.DefaultCellStyle.ForeColor = $Col.Dim; $gr.DefaultCellStyle.SelectionForeColor = $Col.Dim
        } elseif ($r.Blocked) {
            $cell.Value = T 'Blocked' 'Bloqueada'
            $gr.DefaultCellStyle.ForeColor = C '#6e7681'; $gr.DefaultCellStyle.SelectionForeColor = C '#6e7681'
            $blocked++
        } else {
            $cell.Value = T 'Kept' 'Se usa'
            $gr.DefaultCellStyle.ForeColor = $Col.Green; $gr.DefaultCellStyle.SelectionForeColor = $Col.Green
            $kept++
        }
    }
    $summary.Text = (T ("Kept: {0}   ·   Blocked: {1}   ·   Lower ping = closer server" -f $kept, $blocked) ("Se usan: {0}   ·   Se bloquean: {1}   ·   Menos ping = servidor mas cercano" -f $kept, $blocked))
    $summary.ForeColor = $(if ($kept -eq 0) { $Col.Red } else { $Col.Text })
    Update-Buttons
}

function Set-AutoChecks {
    if (-not $State.Results) { return }
    $keys = Get-AutoSelection $State.Results ([int]$numPing.Value) ([int]$numCount.Value) $MinServers
    $State.Painting = $true
    foreach ($gr in $grid.Rows) {
        $r = $gr.Tag
        $gr.Cells['Use'].Value = ((Test-AlwaysOpen $r) -or $keys.Contains((Get-RowKey $r)))
    }
    $State.Painting = $false
    Update-Rows
}

function Show-Results {
    $grid.Rows.Clear()
    $sorted = @($State.Results | Sort-Object @{ Expression = { if ($null -eq $_.Ping) { 99999 } else { $_.Ping } } })
    foreach ($r in $sorted) {
        $ping = '-'; if ($null -ne $r.Ping) { $ping = $r.Ping }
        $jit = '-'; if ($null -ne $r.Jitter) { $jit = $r.Jitter }
        $i = $grid.Rows.Add($false, $r.Provider, $r.Region, $r.Location, $ping, $jit, '')
        $grid.Rows[$i].Tag = $r
        if (Test-AlwaysOpen $r) { $grid.Rows[$i].Cells['Use'].ReadOnly = $true }
    }
    Set-AutoChecks
    if ($grid.Rows.Count -gt 0) { $grid.FirstDisplayedScrollingRowIndex = 0 }
}

function Update-Buttons {
    $hasResults = [bool]$State.Results
    $btnAuto.Enabled = $hasResults -and -not $State.Busy
    $canApply = $hasResults -and $IsAdmin -and -not $State.Busy -and $State.Game -and $State.Game.Targets.Count -gt 0
    if ($canApply) { $canApply = @($State.Results | Where-Object { $_.Blocked }).Count -gt 0 }
    $btnApply.Enabled = $canApply
    $btnRemove.Enabled = $IsAdmin -and -not $State.Busy
    $btnCheck.Enabled = $IsAdmin -and -not $State.Busy -and -not $State.Monitoring
    $btnMonitor.Enabled = $IsAdmin -and ($State.Monitoring -or -not $State.Busy)
}

$grid.add_CurrentCellDirtyStateChanged({
    if ($grid.IsCurrentCellDirty) { [void]$grid.CommitEdit('CurrentCellChange') }
})
$grid.add_CellValueChanged({
    param($s, $e)
    if ($State.Painting -or $e.RowIndex -lt 0) { return }
    if ($grid.Columns[$e.ColumnIndex].Name -eq 'Use') { Update-Rows }
})
$numPing.add_ValueChanged({ Set-AutoChecks })
$numCount.add_ValueChanged({ Set-AutoChecks })
$btnAuto.add_Click({ Set-AutoChecks })

$btnMeasure.add_Click({
    $Sync.Progress = $null
    Set-Busy $true (T 'Finding the game and downloading the official IP lists...' 'Buscando el juego y descargando las listas oficiales de IP...')
    Start-Work -Params @{} -Work {
        $game = Get-GameTargets $null
        $lists = Get-CloudLists
        if (-not $lists) { throw ((T 'Could not download the official IP lists from Google and Amazon. Check your internet connection.' 'No se pudieron descargar las listas oficiales de IP de Google y Amazon. Revisa tu conexion a internet.')) }
        $todo = @(Get-MeasureTargets $lists)
        $results = Measure-AllTargets $todo {
            param($Done, $Total, $Label)
            $Sync.Progress = @{ Done = $Done; Total = $Total; Label = $Label }
        }
        Save-Measurement $results
        [pscustomobject]@{ Game = $game; Lists = $lists; Results = $results; Saved = $null }
    } -OnDone {
        param($r, $err, $msgs)
        $Sync.Progress = $null
        Set-Busy $false
        if ($err) { $statusText.Text = ''; Show-Error $err.Message; return }
        Show-Measured $r
    }
})

function Show-Measured($r) {
    # Shared by a fresh measurement and by the saved one loaded when the window opens.
    $State.Game = $r.Game; $State.Lists = $r.Lists; $State.Results = @($r.Results | ForEach-Object { $_ })
    Show-Results
    if ($r.Game.Targets.Count -eq 0) {
        $statusText.Text = (T 'eFootball was not found (Steam / Xbox app), so rules cannot be applied. Use Run-Console.bat with -GamePath.' 'No se encontro eFootball (Steam / app de Xbox), asi que no se pueden aplicar reglas. Usa la consola con -GamePath.')
        $statusText.ForeColor = $Col.Yellow
    } elseif ($r.Saved) {
        $mins = [int][math]::Floor(((Get-Date) - $r.Saved).TotalMinutes)
        $ago = $(if ($mins -lt 60) { (T '{0} min ago' 'hace {0} min') -f $mins } else { (T '{0} h ago' 'hace {0} h') -f [int][math]::Floor($mins / 60) })
        $statusText.Text = (T "Showing your last measurement ({0}). Press Apply, or Measure servers to measure again." "Mostrando tu ultima medicion ({0}). Pulsa Aplicar, o Medir servidores para medir de nuevo.") -f $ago
        $statusText.ForeColor = $Col.Dim
    } else {
        $statusText.Text = (T ("Measured {0} servers. Nothing has been changed yet: check the list and press Apply." -f $r.Results.Count) ("Se midieron {0} servidores. Todavia no se cambio nada: revisa la lista y pulsa Aplicar." -f $r.Results.Count))
        $statusText.ForeColor = $Col.Dim
    }
    if (-not $IsAdmin) { return }
    $hint.ForeColor = $Col.Dim
    $hint.Text = (T 'Ticked = the game may use it. Unticked = blocked. Tick or untick any server, or change the limits for an automatic choice.' `
                    'Marcado = el juego puede usarlo. Sin marcar = bloqueado. Marca o desmarca servidores, o cambia los limites para una eleccion automatica.')
}

function Open-SavedMeasurement {
    # If there is a recent measurement (last 24 h), show it at once: only the game and the
    # official IP lists are loaded again (a few seconds), so Apply works without measuring.
    $saved = Get-SavedMeasurement 24
    if (-not $saved) { return $false }
    Set-Busy $true (T 'Loading your last measurement...' 'Cargando tu ultima medicion...')
    Start-Work -Params @{ SavedResults = $saved.Results; SavedDate = $saved.Date } -Work {
        $game = Get-GameTargets $null
        $lists = Get-CloudLists
        if (-not $lists) { throw ((T 'Could not download the official IP lists from Google and Amazon. Check your internet connection.' 'No se pudieron descargar las listas oficiales de IP de Google y Amazon. Revisa tu conexion a internet.')) }
        [pscustomobject]@{ Game = $game; Lists = $lists; Results = $SavedResults; Saved = $SavedDate }
    } -OnDone {
        param($r, $err, $msgs)
        Set-Busy $false
        if ($err) { $statusText.Text = ''; Show-Error $err.Message; return }
        Show-Measured $r
    }
    $true
}

$btnApply.add_Click({
    $kept = @($State.Results | Where-Object { -not $_.Blocked -and -not (Test-AlwaysOpen $_) } | Sort-Object Ping)
    if ($kept.Count -eq 0) {
        Show-Error (T 'Keep at least one server, or you will not find matches.' 'Deja al menos un servidor, o no encontraras partidos.')
        return
    }
    $block = Get-BlockRanges $State.Lists $State.Results
    $list = ($kept | Select-Object -First 12 | ForEach-Object { "   - {0}  {1}  ({2} ms)" -f $_.Region, $_.Location, $_.Ping }) -join "`n"
    $msg = (T "These servers stay allowed:`n`n{0}`n`n{1} regions ({2} IP ranges) will be blocked, only for eFootball (UDP and TCP).`n`nRestart the game afterwards.`n`nApply?" `
              "Estos servidores quedan permitidos:`n`n{0}`n`nSe bloquean {1} regiones ({2} rangos de IP), solo para eFootball (UDP y TCP).`n`nDespues reinicia el juego.`n`nAplicar?") -f $list, $block.Regions, $block.Ranges.Count
    if (Get-Process -Name 'eFootball' -ErrorAction SilentlyContinue) {
        $msg = (T "eFootball is running. Do NOT apply this during a match: stay in the menus.`n`n" "eFootball esta abierto. NO lo apliques durante un partido: quedate en los menus.`n`n") + $msg
    }
    if ([Windows.Forms.MessageBox]::Show($msg, 'eFootball Region Lock', 'YesNo', 'Question') -ne 'Yes') { return }
    Set-Busy $true (T 'Creating the firewall rules...' 'Creando las reglas de firewall...')
    $params = @{ Targets = $State.Game.Targets; RangeList = $block.Ranges; Kept = $kept; MaxPing = [int]$numPing.Value; MaxServers = [int]$numCount.Value }
    Start-Work -Params $params -Work {
        Install-ToolRules $Targets $RangeList $Kept 'Window'
    } -OnDone {
        param($r, $err, $msgs)
        Set-Busy $false
        if ($err) {
            $statusText.Text = ''
            Show-Error ((T "Could not create the firewall rules: {0}`n`nThe partial changes were undone. Your previous rules (if any) were kept." "No se pudieron crear las reglas de firewall: {0}`n`nSe deshicieron los cambios a medias. Tus reglas anteriores (si las habia) se mantienen.") -f $err.Message)
        } else {
            $statusText.ForeColor = $Col.Green
            $statusText.Text = (T ("Done: {0} rule(s) created. Restart eFootball now. Re-run it every few weeks: Google and Amazon add new IP ranges." -f $r.Created) ("Listo: {0} regla(s) creadas. Reinicia eFootball ahora. Vuelve a hacerlo cada pocas semanas: Google y Amazon agregan rangos nuevos." -f $r.Created))
        }
        Update-RulesStatus
    }
})

$btnRemove.add_Click({
    if ([Windows.Forms.MessageBox]::Show((T 'Remove every rule created by this tool? eFootball will be able to use every server again.' 'Quitar todas las reglas creadas por esta herramienta? eFootball volvera a poder usar todos los servidores.'),
            'eFootball Region Lock', 'YesNo', 'Question') -ne 'Yes') { return }
    Set-Busy $true (T 'Removing the rules...' 'Quitando las reglas...')
    Start-Work -Params @{} -Work { Remove-ToolRules } -OnDone {
        param($r, $err, $msgs)
        Set-Busy $false
        if ($err) { Show-Error $err.Message } else {
            $statusText.ForeColor = $Col.Green
            $statusText.Text = (T ("Removed {0} rule(s). eFootball can use every server again." -f $r) ("Se quitaron {0} regla(s). eFootball vuelve a poder usar todos los servidores." -f $r))
        }
        Update-RulesStatus
    }
})

# ---------------------------------------------------------------- behaviour: current match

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

# Shared by "Check" and "Monitor": find the match server and identify it.
$FindMatchWork = @'
if (-not (Test-PktmonAvailable)) { throw (T 'This option needs Windows 10 version 2004 or newer (pktmon).' 'Esta opcion necesita Windows 10 version 2004 o superior (pktmon).') }
$peer = Find-MatchPeer
if (-not $peer) { return [pscustomobject]@{ Ok = $false } }
if (-not $peer.Ip -or $peer.Packets -lt (10 * $CaptureSeconds)) {
    return [pscustomobject]@{ Ok = $false; Reason = (T 'No match traffic found. Use it while a match is being played (not in the menus).' 'No se encontro trafico de partido. Usalo mientras se juega un partido (no en los menus).') }
}
$lists = Get-CloudLists
if (-not $lists) { return [pscustomobject]@{ Ok = $false } }
$info = Get-MatchInfo $peer (New-CloudTable $lists)
$target = Get-PingTarget $peer $info $lists
$src = ''; if ($target.Estimated) { $src = ' (est.)' }
'@

function Show-MatchProblem($r, $err, $msgs) {
    $text = ''
    if ($err) { $text = $err.Message }
    elseif ($r -and $r.PSObject.Properties['Reason'] -and $r.Reason) { $text = $r.Reason }
    elseif ($msgs.Count -gt 0) { $text = $msgs[$msgs.Count - 1] }
    $matchNote.ForeColor = $Col.Yellow
    $matchNote.Text = $text
    $statusText.Text = ''
}

$btnCheck.add_Click({
    $State.MatchJob = $true
    Set-Card $null $null
    $matchNote.Text = ''
    Set-Busy $true ((T 'Looking at {0} seconds of the game''s traffic, then 10 pings...' 'Observando {0} segundos del trafico del juego y luego 10 pings...') -f $CaptureSeconds)
    $work = [scriptblock]::Create($FindMatchWork + @'

$stats = Measure-Icmp $target.Ip 10 300
$saved = Save-History $info $stats ('Check' + $src)
[pscustomobject]@{ Ok = $true; Info = $info; Stats = $stats; Saved = $saved; Estimated = $target.Estimated }
'@)
    Start-Work -Params @{} -Work $work -OnDone {
        param($r, $err, $msgs)
        $State.MatchJob = $false
        Set-Busy $false
        if ($err -or -not $r -or -not $r.Ok) { Show-MatchProblem $r $err $msgs; return }
        Set-Card $r.Info $r.Stats $r.Estimated
        if ($r.Estimated) { $matchNote.ForeColor = $Col.Dim; $matchNote.Text = (T 'The game server ignores ping, so another server in the same zone was measured: same place and route, a close estimate.' 'El servidor del partido ignora el ping, asi que se midio otro servidor de la misma zona: mismo lugar y misma ruta, una estimacion cercana.') }
        $statusText.Text = (T 'Saved in your match history (only on this PC, without the opponent''s IP).' 'Guardado en tu historial (solo en este PC, sin la IP del rival).')
        if ($r.Info.Type -eq 'P2P') {
            $matchNote.ForeColor = $Col.Yellow
            $matchNote.Text = (T 'This match goes directly between players, so the firewall rules of this tool do not affect it.' 'Este partido va directo entre jugadores, asi que las reglas de esta herramienta no lo afectan.')
        }
    }
})

$btnMonitor.add_Click({
    if ($State.Monitoring) { $Sync.StopMonitor = $true; $btnMonitor.Enabled = $false; return }
    Set-Card $null $null
    $matchNote.Text = ''
    $Sync.StopMonitor = $false; $Sync.Monitor = $null
    $State.Monitoring = $true; $State.MatchJob = $true
    $btnMonitor.Text = (T 'Stop monitor' 'Detener monitor'); Set-ButtonColors $btnMonitor $Col.Red $Col.Back
    Set-Busy $true ((T 'Looking at {0} seconds of the game''s traffic...' 'Observando {0} segundos del trafico del juego...') -f $CaptureSeconds)
    $btnMonitor.Enabled = $true
    $work = [scriptblock]::Create($FindMatchWork + @'

$Sync.Monitor = @{ Info = $info; Stats = $null; Estimated = $target.Estimated }
$ping = New-Object Net.NetworkInformation.Ping
$window = New-Object System.Collections.Generic.List[object]
$all = New-Object System.Collections.Generic.List[double]
$sent = 0; $lostTotal = 0; $failStreak = 0; $endReason = ''
while (-not $Sync.StopMonitor) {
    $tick = [Diagnostics.Stopwatch]::StartNew()
    if (-not (Get-Process -Id $peer.ProcessId -ErrorAction SilentlyContinue)) { break }
    $rtt = $null
    try { $rep = $ping.Send($target.Ip, 1000); if ($rep.Status -eq 'Success') { $rtt = [double]$rep.RoundtripTime } } catch { }
    $sent++
    if ($null -eq $rtt) { $lostTotal++; $failStreak++ } else { $failStreak = 0; $all.Add($rtt) }
    $window.Add($rtt); if ($window.Count -gt 30) { $window.RemoveAt(0) }
    $ok = @($window | Where-Object { $null -ne $_ })
    $s = $null; if ($ok.Count -ge 3) { $s = Get-Stats ([double[]]$ok) }
    $loss = [int][math]::Round(100 * ($window.Count - $ok.Count) / $window.Count)
    if ($s) { $Sync.Monitor = @{ Info = $info; Estimated = $target.Estimated; Stats = [pscustomobject]@{ Ping = $s.Median; Jitter = $s.Jitter; Loss = $loss; Now = $rtt } } }
    if ($failStreak -ge 10) { $endReason = (T 'No replies for 10 seconds: the match probably ended or the server ignores ping.' 'Sin respuesta durante 10 segundos: probablemente termino el partido o el servidor ignora el ping.'); break }
    $wait = 1000 - [int]$tick.ElapsedMilliseconds
    if ($wait -gt 0) { Start-Sleep -Milliseconds $wait }
}
$ping.Dispose()
$st = Get-Stats ([double[]]$all.ToArray())
$stats = [pscustomobject]@{
    Ping   = $(if ($st) { $st.Median } else { $null })
    Jitter = $(if ($st) { $st.Jitter } else { $null })
    Loss   = $(if ($sent -gt 0) { [int][math]::Round(100 * $lostTotal / $sent) } else { 0 })
}
$saved = $false
if ($sent -ge 3) { $saved = Save-History $info $stats ('Monitor' + $src) }
[pscustomobject]@{ Ok = $true; Info = $info; Stats = $stats; Saved = $saved; Sent = $sent; EndReason = $endReason; Estimated = $target.Estimated }
'@)
    Start-Work -Params @{} -Work $work -OnDone {
        param($r, $err, $msgs)
        $State.Monitoring = $false; $State.MatchJob = $false
        $Sync.Monitor = $null
        $btnMonitor.Text = (T 'Live monitor' 'Monitor en vivo'); Set-ButtonColors $btnMonitor $Col.Panel $Col.Text
        Set-Busy $false
        if ($err -or -not $r -or -not $r.Ok) { Show-MatchProblem $r $err $msgs; return }
        Set-Card $r.Info $r.Stats $r.Estimated
        if ($r.Estimated) { $matchNote.ForeColor = $Col.Dim; $matchNote.Text = (T 'The game server ignores ping, so another server in the same zone was measured: same place and route, a close estimate.' 'El servidor del partido ignora el ping, asi que se midio otro servidor de la misma zona: mismo lugar y misma ruta, una estimacion cercana.') }
        if ($r.EndReason) { $matchNote.ForeColor = $Col.Yellow; $matchNote.Text = $r.EndReason }
        if ($r.Saved) { $statusText.Text = (T 'Monitor stopped. Saved in your match history (only on this PC, without the opponent''s IP).' 'Monitor detenido. Guardado en tu historial (solo en este PC, sin la IP del rival).') }
        else { $statusText.Text = (T 'The monitor stopped before it could measure anything, so nothing was saved.' 'El monitor se detuvo antes de poder medir, asi que no se guardo nada.') }
    }
})

# ---------------------------------------------------------------- behaviour: history

function Update-History {
    $histGrid.Rows.Clear()
    if (-not (Test-Path -LiteralPath $HistoryFile)) {
        $histSummary.Text = (T 'No matches saved yet. Use "Check current match" or "Live monitor" during a match.' 'Todavia no hay partidos guardados. Usa "Revisar partido actual" o "Monitor en vivo" durante un partido.')
        return
    }
    $rows = @(Import-Csv -LiteralPath $HistoryFile)
    foreach ($h in ($rows | Select-Object -Last 100 | Sort-Object Date -Descending)) {
        [void]$histGrid.Rows.Add($h.Date, $h.Type, $h.Cloud, $h.Region, $h.Location, $h.PingMs, $h.JitterMs, $h.LossPct, $h.Quality)
    }
    $lines = $rows | Group-Object { if ($_.Type -eq 'P2P') { 'Peer-to-peer' } else { "$($_.Region) $($_.Location)".Trim() } } | ForEach-Object {
        $pings = @($_.Group | Where-Object { $_.PingMs -match '^\d+$' } | ForEach-Object { [int]$_.PingMs })
        $avg = '-'; if ($pings.Count -gt 0) { $avg = [int][math]::Round(($pings | Measure-Object -Average).Average) }
        [pscustomobject]@{ Name = $_.Name; Count = $_.Count; Avg = $avg }
    } | Sort-Object Count -Descending | Select-Object -First 4 | ForEach-Object {
        (T '{0}: {1} matches, {2} ms avg' '{0}: {1} partidos, {2} ms de media') -f $_.Name, $_.Count, $_.Avg
    }
    $histSummary.Text = (T 'Most played servers:  ' 'Servidores mas jugados:  ') + ($lines -join '   ·   ')
}
$btnHistRefresh.add_Click({ Update-History })
$btnHistClear.add_Click({
    if (-not (Test-Path -LiteralPath $HistoryFile)) { Update-History; return }
    $n = @(Import-Csv -LiteralPath $HistoryFile).Count
    $q = (T "Delete your match history ({0} matches)? This cannot be undone." "Borrar tu historial de partidos ({0} partidos)? No se puede deshacer.") -f $n
    if ([Windows.Forms.MessageBox]::Show($q, 'eFootball Region Lock', 'YesNo', 'Warning') -ne 'Yes') { return }
    try {
        Remove-Item -LiteralPath $HistoryFile -Force
        $statusText.ForeColor = $Col.Dim
        $statusText.Text = (T 'Match history deleted.' 'Historial de partidos borrado.')
    } catch { Show-Error $_.Exception.Message }
    Update-History
})
$btnHistFolder.add_Click({
    if (-not (Test-Path -LiteralPath $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }
    Start-Process explorer.exe $DataDir
})

# ---------------------------------------------------------------- timer + start

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 200
$timer.add_Tick({
    $p = $Sync.Progress
    if ($p) {
        $progress.Style = 'Continuous'; $progress.Maximum = $p.Total; $progress.Value = [Math]::Min($p.Done, $p.Total)
        $statusText.ForeColor = $Col.Dim
        $statusText.Text = (T 'Measuring {0} of {1}  ·  {2}' 'Midiendo {0} de {1}  ·  {2}') -f $p.Done, $p.Total, $p.Label
    }
    $m = $Sync.Monitor
    if ($State.Monitoring -and $m) {
        Set-Card $m.Info $m.Stats ([bool]$m.Estimated)
        if ($m.Estimated) { $matchNote.ForeColor = $Col.Dim; $matchNote.Text = (T 'The game server ignores ping, so another server in the same zone was measured: same place and route, a close estimate.' 'El servidor del partido ignora el ping, asi que se midio otro servidor de la misma zona: mismo lugar y misma ruta, una estimacion cercana.') }
        $statusText.Text = (T 'Live monitor running (1 ping per second). Press "Stop monitor" when you are done.' 'Monitor en vivo activo (1 ping por segundo). Pulsa "Detener monitor" cuando termines.')
    }
    Complete-Jobs
})

$form.add_Shown({
    Show-Page 'Servers'
    $timer.Start()
    Update-RulesStatus
    Update-Buttons
    if ($IsAdmin) {
        $hint.Text = (T 'Press "Measure servers" to start (under a minute). Nothing changes until you press Apply.' 'Pulsa "Medir servidores" para empezar (menos de un minuto). No cambia nada hasta que pulses Aplicar.')
    } else {
        $hint.ForeColor = $Col.Yellow
        $hint.Text = (T 'Opened without administrator rights: you can measure, but not apply rules. Open it with Run.bat.' 'Abierto sin permisos de administrador: puedes medir, pero no aplicar reglas. Abrelo con Run.bat.')
    }
    [void](Open-SavedMeasurement)
})

$form.add_FormClosing({
    $Sync.StopMonitor = $true
    $timer.Stop()
    foreach ($job in @($State.Jobs)) { try { $job.Ps.Stop(); $job.Ps.Dispose(); $job.Rs.Dispose() } catch { } }
    if (-not $State.MatchJob) { return }
    # A match check may have been capturing: make sure no pktmon capture is left running.
    try { & pktmon.exe stop 2>$null | Out-Null } catch { }
})

if (-not $NoShow) {
    [void]$form.ShowDialog()
    $form.Dispose()
}
