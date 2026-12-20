# Window / Live ping of the Servers page. It only draws: which servers are sampled and how is
# decided by LivePing, and nothing here changes the results, the ticks or the saved measurement.

function Initialize-LiveSwitch {
    $script:chkLive = New-Object Windows.Forms.CheckBox
    $chkLive.Appearance = 'Button'; $chkLive.FlatStyle = 'Flat'; $chkLive.FlatAppearance.BorderSize = 0
    $chkLive.FlatAppearance.CheckedBackColor = $Col.AccentDark
    $chkLive.Font = $FontBold; $chkLive.TextAlign = 'MiddleCenter'; $chkLive.Width = 170; $chkLive.Dock = 'Right'
    $chkLive.Cursor = [Windows.Forms.Cursors]::Hand; $chkLive.Enabled = $false
    $script:tip = New-Object Windows.Forms.ToolTip
    $tip.SetToolTip($chkLive, (T "Measures the servers under your max ping again every 2.5 seconds.`nEach value is a single real sample, so small jumps are normal.`nIt is only shown: your choice does not change. Turn it off while you play." `
                                 "Vuelve a medir cada 2,5 segundos los servidores por debajo de tu ping maximo.`nCada valor es una sola muestra real, asi que es normal que salte un poco.`nSolo se muestra: no cambia tu eleccion. Apagalo mientras juegas."))
    $summary.Controls.Add($chkLive)
    $chkLive.add_CheckedChanged({ if ($chkLive.Checked) { Start-LivePing } else { Stop-LivePing } })
    $chkLive.add_EnabledChanged({ Set-LiveLook })
    $numPing.add_ValueChanged({ if ($State.Live) { $State.Live.Limit = [int]$numPing.Value } })
    $form.add_Resize({ if ($form.WindowState -eq 'Minimized') { Stop-LivePing } })

    # Only runs while a new value is fading.
    $script:fadeTimer = New-Object Windows.Forms.Timer
    $fadeTimer.Interval = 40
    $fadeTimer.add_Tick({ Update-Fade })
    Set-LiveLook
}

function Set-LiveLook {
    $chkLive.Text = $(if ($chkLive.Checked) { T 'Live ping: on' 'Ping en vivo: si' } else { T 'Live ping: off' 'Ping en vivo: no' })
    if (-not $chkLive.Enabled) { $chkLive.BackColor = $Col.Panel; $chkLive.ForeColor = C '#484f58' }
    elseif ($chkLive.Checked) { $chkLive.BackColor = $Col.AccentDark; $chkLive.ForeColor = $Col.Text }
    else { $chkLive.BackColor = $Col.Panel; $chkLive.ForeColor = $Col.Text }
}

function Start-LivePing {
    # Every run has its own Live table, so a run that is still stopping cannot disturb a new one.
    $State.Live = [hashtable]::Synchronized(@{ Stop = $false; Limit = [int]$numPing.Value; Round = $null })
    Set-LiveLook
    Start-Work -Params @{ Live = $State.Live; Results = $State.Results; Lists = $State.Lists; Addresses = $State.Addresses } -Work {
        Invoke-LivePing $Results $Lists $Addresses { $Live.Limit } { $Live.Stop } { param($Round) $Live.Round = $Round }
    } -OnDone {
        param($r, $err, $msgs)
        if ($err) { Stop-LivePing; Show-Error $err.Message }
    }
}

function Stop-LivePing {
    # Back to the measured values. The background job ends by itself within a second.
    if (-not $State.Live) { return }
    $State.Live.Stop = $true
    $State.Live = $null
    $fadeTimer.Stop()
    $chkLive.Checked = $false
    Set-LiveLook
    foreach ($gr in $grid.Rows) { Reset-PingCell $gr }
}

function Reset-PingCell($GridRow) {
    $cell = $GridRow.Cells['Ping']
    $cell.Style = $null
    $cell.Value = $(if ($null -ne $GridRow.Tag.Ping) { $GridRow.Tag.Ping } else { '-' })
}

function Update-LivePing {
    # Called by the timer of the window: draws the last round, if there is a new one.
    if (-not $State.Live -or -not $State.Live.Round) { return }
    $round = $State.Live.Round; $State.Live.Round = $null
    $State.Fading = @()
    foreach ($gr in $grid.Rows) {
        $value = $round[(Get-ServerKey $gr.Tag)]
        if ($null -eq $value) { if ($gr.Cells['Ping'].HasStyle) { Reset-PingCell $gr }; continue }   # over the limit: static
        $cell = $gr.Cells['Ping']
        $color = $Col.Accent
        if ($value -eq 'NoReply') { $cell.Value = T 'no reply' 'sin resp.'; $color = $Col.Red }
        elseif ($value -eq 'Searching') { $cell.Value = '...'; $color = $Col.Dim }
        else { $cell.Value = $value; $State.Fading += $gr }
        $cell.Style.ForeColor = $color; $cell.Style.SelectionForeColor = $color
    }
    $State.FadeClock = [Diagnostics.Stopwatch]::StartNew()
    Update-Fade
    $fadeTimer.Start()
}

function Get-Blend($From, $To, [double]$Part) {
    $mix = { param($a, $b) [int]($a + ($b - $a) * $Part) }
    [Drawing.Color]::FromArgb((& $mix $From.R $To.R), (& $mix $From.G $To.G), (& $mix $From.B $To.B))
}

function Update-Fade {
    # The cell of a new value lights up and goes out in 0.8 s. The number itself never rolls from
    # one value to the next: the ones in between would be made up.
    # It starts at 0.4, not at full colour, so the number is always easy to read.
    $part = [Math]::Min(1.0, 0.4 + 0.6 * $State.FadeClock.ElapsedMilliseconds / 800)
    foreach ($gr in $State.Fading) {
        $normal = $(if ($gr.Index % 2) { $Col.RowAlt } else { $Col.Back })
        $style = $gr.Cells['Ping'].Style
        $style.BackColor = Get-Blend $Col.AccentDark $normal $part
        $style.SelectionBackColor = Get-Blend $Col.AccentDark $Col.Select $part
    }
    if ($part -ge 1) { $fadeTimer.Stop() }
}
