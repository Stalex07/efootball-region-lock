# Window / History page: the saved matches.

function Initialize-HistoryPage {
    $script:pageHistory = New-Object Windows.Forms.Panel
    $pageHistory.Dock = 'Fill'; $pageHistory.Visible = $false
    $script:histBar = New-Object Windows.Forms.FlowLayoutPanel
    $histBar.Dock = 'Top'; $histBar.Height = 44; $histBar.Padding = New-Object Windows.Forms.Padding(0, 4, 0, 0)
    $script:btnHistRefresh = New-Button (T 'Refresh' 'Actualizar') $Col.Panel $Col.Text
    $script:btnHistFolder = New-Button (T 'Open folder' 'Abrir carpeta') $Col.Panel $Col.Text
    $script:btnHistClear = New-Button (T 'Delete history' 'Borrar historial') $Col.Panel $Col.Red
    $histBar.Controls.AddRange(@($btnHistRefresh, $btnHistFolder, $btnHistClear))
    $script:histGrid = New-Grid
    Add-Column $histGrid 'Date' (T 'Date' 'Fecha') 16
    Add-Column $histGrid 'Type' (T 'Type' 'Tipo') 9
    Add-Column $histGrid 'Cloud' (T 'Cloud' 'Nube') 12
    Add-Column $histGrid 'Region' (T 'Region' 'Region') 20
    Add-Column $histGrid 'City' (T 'City' 'Ciudad') 16
    Add-Column $histGrid 'Ping' 'Ping' 8 'MiddleRight'
    Add-Column $histGrid 'Jitter' 'Jitter' 8 'MiddleRight'
    Add-Column $histGrid 'Loss' (T 'Loss %' 'Perdida %') 9 'MiddleRight'
    Add-Column $histGrid 'Quality' (T 'Quality' 'Calidad') 10
    $script:histSummary = New-Label '' $FontBase $Col.Dim
    $histSummary.Dock = 'Bottom'; $histSummary.AutoSize = $false; $histSummary.Height = 60; $histSummary.TextAlign = 'TopLeft'
    $pageHistory.Controls.Add($histGrid)
    $pageHistory.Controls.Add($histSummary)
    $pageHistory.Controls.Add($histBar)

    $btnHistRefresh.add_Click({ Update-History })
    $btnHistClear.add_Click({ Clear-SavedHistory })
    $btnHistFolder.add_Click({ Open-HistoryFolder })
}

function Update-History {
    $histGrid.Rows.Clear()
    $rows = Get-MatchHistory
    if ($null -eq $rows) {
        $histSummary.Text = (T 'No matches saved yet. Use "Check current match" or "Live monitor" during a match.' 'Todavia no hay partidos guardados. Usa "Revisar partido actual" o "Monitor en vivo" durante un partido.')
        return
    }
    foreach ($h in ($rows | Select-Object -Last 100 | Sort-Object Date -Descending)) {
        [void]$histGrid.Rows.Add($h.Date, $h.Type, $h.Cloud, $h.Region, $h.Location, $h.PingMs, $h.JitterMs, $h.LossPct, $h.Quality)
    }
    $lines = Get-HistorySummary $rows | Select-Object -First 4 | ForEach-Object {
        (T '{0}: {1} matches, {2} ms avg' '{0}: {1} partidos, {2} ms de media') -f $_.Server, $_.Matches, $_.AvgPing
    }
    $histSummary.Text = (T 'Most played servers:  ' 'Servidores mas jugados:  ') + ($lines -join '   ·   ')
}

function Clear-SavedHistory {
    $rows = Get-MatchHistory
    if ($null -eq $rows) { Update-History; return }
    $n = $rows.Count
    $q = (T "Delete your match history ({0} matches)? This cannot be undone." "Borrar tu historial de partidos ({0} partidos)? No se puede deshacer.") -f $n
    if ([Windows.Forms.MessageBox]::Show($q, 'eFootball Region Lock', 'YesNo', 'Warning') -ne 'Yes') { return }
    try {
        Remove-MatchHistory
        $statusText.ForeColor = $Col.Dim
        $statusText.Text = (T 'Match history deleted.' 'Historial de partidos borrado.')
    } catch { Show-Error $_.Exception.Message }
    Update-History
}

function Open-HistoryFolder {
    Initialize-DataFolder
    Start-Process explorer.exe (Get-AppInfo).DataDir
}
