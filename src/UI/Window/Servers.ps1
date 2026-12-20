# Window / Servers page: measure, choose, apply and remove.

function Initialize-ServersPage {
    $script:pageServers = New-Object Windows.Forms.Panel
    $pageServers.Dock = 'Fill'

    $script:toolbar = New-Object Windows.Forms.FlowLayoutPanel
    $toolbar.Dock = 'Top'; $toolbar.Height = 44; $toolbar.WrapContents = $false; $toolbar.Padding = New-Object Windows.Forms.Padding(0, 4, 0, 0)
    $script:btnMeasure = New-Button (T '1. Measure servers' '1. Medir servidores') $Col.Accent
    $script:lblPing = New-Label (T 'Max ping (ms)' 'Ping maximo (ms)') $FontBase $Col.Dim
    $lblPing.Margin = New-Object Windows.Forms.Padding(14, 8, 6, 0)
    $script:numPing = New-Number 10 500 $Settings.MaxPing
    $script:lblCount = New-Label (T 'Max servers' 'Max. servidores') $FontBase $Col.Dim
    $lblCount.Margin = New-Object Windows.Forms.Padding(0, 8, 6, 0)
    $script:numCount = New-Number 0 50 $Settings.MaxServers
    $script:btnAuto = New-Button (T 'Automatic choice' 'Eleccion automatica') $Col.Panel $Col.Text
    $script:btnApply = New-Button (T '2. Apply' '2. Aplicar') $Col.Green
    $script:btnRemove = New-Button (T 'Remove rules' 'Quitar reglas') $Col.Panel $Col.Red
    $toolbar.Controls.AddRange(@($btnMeasure, $lblPing, $numPing, $lblCount, $numCount, $btnAuto, $btnApply, $btnRemove))

    $script:hint = New-Label '' $FontBase $Col.Dim
    $hint.Dock = 'Top'; $hint.AutoSize = $false; $hint.Height = 30; $hint.TextAlign = 'MiddleLeft'

    $script:grid = New-Grid
    $script:colUse = New-Object Windows.Forms.DataGridViewCheckBoxColumn
    $colUse.Name = 'Use'; $colUse.HeaderText = (T 'Keep' 'Usar'); $colUse.FillWeight = 7; $colUse.SortMode = 'NotSortable'
    [void]$grid.Columns.Add($colUse)
    Add-Column $grid 'Cloud' (T 'Cloud' 'Nube') 10
    Add-Column $grid 'Region' (T 'Region' 'Region') 22
    Add-Column $grid 'City' (T 'City' 'Ciudad') 20
    Add-Column $grid 'Ping' (T 'Ping (ms)' 'Ping (ms)') 9 'MiddleRight'
    Add-Column $grid 'Jitter' 'Jitter (ms)' 9 'MiddleRight'
    Add-Column $grid 'State' (T 'Status' 'Estado') 23

    $script:summary = New-Label '' $FontBold $Col.Text
    $summary.Dock = 'Bottom'; $summary.AutoSize = $false; $summary.Height = 30; $summary.TextAlign = 'MiddleLeft'

    $pageServers.Controls.Add($grid)
    $pageServers.Controls.Add($summary)
    $pageServers.Controls.Add($hint)
    $pageServers.Controls.Add($toolbar)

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
    $btnMeasure.add_Click({ Invoke-Measure })
    $btnApply.add_Click({ Invoke-Apply })
    $btnRemove.add_Click({ Invoke-Remove })
    Initialize-LiveSwitch
}

# ---------------------------------------------------------------- the list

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

function Get-SelectedKeys {
    $keys = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($gr in $grid.Rows) {
        $r = $gr.Tag
        if ($gr.Cells['Use'].Value -eq $true -and -not (Test-AlwaysOpen $r)) { [void]$keys.Add((Get-ServerKey $r)) }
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
            elseif (Test-ProtectedRegion $r) { $why = T 'Always open (game services)' 'Siempre abierta (servicios del juego)' }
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
    $keys = Get-AutoSelection $State.Results ([int]$numPing.Value) ([int]$numCount.Value) $Settings.MinServers
    $State.Painting = $true
    foreach ($gr in $grid.Rows) {
        $r = $gr.Tag
        $gr.Cells['Use'].Value = ((Test-AlwaysOpen $r) -or $keys.Contains((Get-ServerKey $r)))
    }
    $State.Painting = $false
    Update-Rows
}

# ---------------------------------------------------------------- measuring

function Invoke-Measure {
    Stop-LivePing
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

function Show-Measured($r) {
    # Shared by a fresh measurement and by the saved one loaded when the window opens.
    Stop-LivePing
    $State.Addresses = @{}      # filled in by the live ping, so a Local Zone is looked for only once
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

# ---------------------------------------------------------------- rules

function Invoke-Apply {
    Stop-LivePing
    $kept = Get-KeptServers $State.Results (Get-SelectedKeys)
    if ($kept.Count -eq 0) {
        Show-Error (T 'Keep at least one server, or you will not find matches.' 'Deja al menos un servidor, o no encontraras partidos.')
        return
    }
    $block = Get-BlockRanges $State.Lists $State.Results
    $list = ($kept | Select-Object -First 12 | ForEach-Object { "   - {0}  {1}  ({2} ms)" -f $_.Region, $_.Location, $_.Ping }) -join "`n"
    $msg = (T "These servers stay allowed:`n`n{0}`n`n{1} regions ({2} IP ranges) will be blocked, only for eFootball (UDP and TCP).`n`nRestart the game afterwards.`n`nApply?" `
              "Estos servidores quedan permitidos:`n`n{0}`n`nSe bloquean {1} regiones ({2} rangos de IP), solo para eFootball (UDP y TCP).`n`nDespues reinicia el juego.`n`nAplicar?") -f $list, $block.Regions, $block.Ranges.Count
    if (Test-GameRunning) {
        $msg = (T "eFootball is running. Do NOT apply this during a match: stay in the menus.`n`n" "eFootball esta abierto. NO lo apliques durante un partido: quedate en los menus.`n`n") + $msg
    }
    if ([Windows.Forms.MessageBox]::Show($msg, 'eFootball Region Lock', 'YesNo', 'Question') -ne 'Yes') { return }
    Set-Busy $true (T 'Creating the firewall rules...' 'Creando las reglas de firewall...')
    $params = @{ Targets = $State.Game.Targets; RangeList = $block.Ranges; Kept = $kept; MaxPing = [int]$numPing.Value; MaxServers = [int]$numCount.Value; MinServers = $Settings.MinServers }
    Start-Work -Params $params -Work {
        Install-ToolRules $Targets $RangeList $Kept 'Window' $MaxPing $MaxServers $MinServers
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
}

function Invoke-Remove {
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
}
