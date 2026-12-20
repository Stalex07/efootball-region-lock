# Window / Layout: the frame around the pages (header, navigation, status bar) and what all the
# pages share: changing page, the rules status, the busy state and which buttons are enabled.

function Initialize-Layout {
    $script:form = New-Object Windows.Forms.Form
    $form.Text = "eFootball Region Lock v$((Get-AppInfo).Version)"
    $form.StartPosition = 'CenterScreen'
    $form.AutoScaleMode = 'Dpi'
    $form.ClientSize = New-Object Drawing.Size(1000, 660)
    $form.MinimumSize = New-Object Drawing.Size(860, 560)
    $form.BackColor = $Col.Back; $form.ForeColor = $Col.Text; $form.Font = $FontBase
    try { $form.Icon = [Drawing.Icon]::ExtractAssociatedIcon((Get-Process -Id $PID).Path) } catch { }

    # header
    $script:header = New-Object Windows.Forms.Panel
    $header.Dock = 'Top'; $header.Height = 74; $header.BackColor = $Col.Panel; $header.Padding = New-Object Windows.Forms.Padding(18, 10, 18, 8)
    $script:title = New-Label 'eFootball Region Lock' $FontTitle
    $title.Location = New-Object Drawing.Point(18, 10); $title.Margin = New-Object Windows.Forms.Padding(0)
    $script:subtitle = New-Label ("v{0}  ·  {1}" -f (Get-AppInfo).Version, (T 'Play on servers close to you' 'Juega en servidores cercanos a ti')) $FontBase $Col.Dim
    $subtitle.Location = New-Object Drawing.Point(20, 44)
    $script:headerRight = New-Object Windows.Forms.Panel
    $headerRight.Dock = 'Right'; $headerRight.Width = 460; $headerRight.BackColor = $Col.Panel
    $script:rulesPill = New-Label (T 'Checking rules...' 'Revisando reglas...') $FontBold $Col.Dim
    $rulesPill.AutoSize = $false; $rulesPill.Dock = 'Top'; $rulesPill.Height = 28; $rulesPill.TextAlign = 'MiddleRight'
    $script:creditLink = New-Object Windows.Forms.LinkLabel
    $creditLink.Text = (Get-AppInfo).Credit; $creditLink.Font = $FontSmall; $creditLink.LinkColor = $Col.Green; $creditLink.ActiveLinkColor = $Col.Accent
    $creditLink.AutoSize = $false; $creditLink.Dock = 'Top'; $creditLink.Height = 24; $creditLink.TextAlign = 'MiddleRight'
    $creditLink.add_LinkClicked({ Start-Process 'https://www.instagram.com/mrstalex/' })
    $headerRight.Controls.Add($creditLink)
    $headerRight.Controls.Add($rulesPill)
    $header.Controls.AddRange(@($headerRight, $title, $subtitle))

    # navigation
    $script:nav = New-Object Windows.Forms.FlowLayoutPanel
    $nav.Dock = 'Top'; $nav.Height = 46; $nav.BackColor = $Col.Back; $nav.Padding = New-Object Windows.Forms.Padding(14, 8, 14, 0)
    $script:navServers = New-Button (T 'Servers' 'Servidores') $Col.Panel $Col.Text 150
    $script:navMatch   = New-Button (T 'Current match' 'Partido actual') $Col.Panel $Col.Text 150
    $script:navHistory = New-Button (T 'History' 'Historial') $Col.Panel $Col.Text 150
    $nav.Controls.AddRange(@($navServers, $navMatch, $navHistory))

    # status bar
    $script:statusBar = New-Object Windows.Forms.Panel
    $statusBar.Dock = 'Bottom'; $statusBar.Height = 34; $statusBar.BackColor = $Col.Panel; $statusBar.Padding = New-Object Windows.Forms.Padding(14, 0, 14, 0)
    $script:statusText = New-Label '' $FontBase $Col.Dim
    $statusText.AutoSize = $false; $statusText.Dock = 'Fill'; $statusText.TextAlign = 'MiddleLeft'; $statusText.Margin = New-Object Windows.Forms.Padding(0)
    $script:progress = New-Object Windows.Forms.ProgressBar
    $progress.Dock = 'Right'; $progress.Width = 260; $progress.Visible = $false
    $script:progressWrap = New-Object Windows.Forms.Panel
    $progressWrap.Dock = 'Right'; $progressWrap.Width = 260; $progressWrap.Padding = New-Object Windows.Forms.Padding(0, 9, 0, 9)
    $progressWrap.Controls.Add($progress)
    $statusBar.Controls.AddRange(@($statusText, $progressWrap))

    $script:body = New-Object Windows.Forms.Panel
    $body.Dock = 'Fill'; $body.Padding = New-Object Windows.Forms.Padding(14, 6, 14, 10)

    $navServers.add_Click({ Show-Page 'Servers' })
    $navMatch.add_Click({ Show-Page 'Match' })
    $navHistory.add_Click({ Show-Page 'History' })
}

function Join-Layout {
    # The pages must exist before this. The order matters: what is added last is docked first.
    $body.Controls.AddRange(@($pageServers, $pageMatch, $pageHistory))
    $form.Controls.Add($body)
    $form.Controls.Add($statusBar)
    $form.Controls.Add($nav)
    $form.Controls.Add($header)
}

function Show-Page([string]$Name) {
    if ($Name -ne 'Servers') { Stop-LivePing }
    $pageServers.Visible = ($Name -eq 'Servers')
    $pageMatch.Visible = ($Name -eq 'Match')
    $pageHistory.Visible = ($Name -eq 'History')
    foreach ($p in @(@($navServers, 'Servers'), @($navMatch, 'Match'), @($navHistory, 'History'))) {
        if ($p[1] -eq $Name) { Set-ButtonColors $p[0] $Col.AccentDark $Col.Text }
        else { Set-ButtonColors $p[0] $Col.Panel $Col.Dim }
    }
    if ($Name -eq 'History') { Update-History }
}

function Show-Error([string]$Text) {
    [void][Windows.Forms.MessageBox]::Show($Text, 'eFootball Region Lock', 'OK', 'Error')
}

function Set-Busy([bool]$Busy, [string]$Text = '') {
    $State.Busy = $Busy
    $progress.Visible = $Busy
    if ($Busy) { $progress.Style = 'Marquee'; $statusText.Text = $Text }
    foreach ($b in $btnMeasure, $btnApply, $btnRemove, $btnCheck, $btnAuto, $chkLive) { $b.Enabled = -not $Busy }
    if (-not $Busy) { Update-Buttons }
}

function Update-Buttons {
    $hasResults = [bool]$State.Results
    $btnAuto.Enabled = $hasResults -and -not $State.Busy
    $chkLive.Enabled = $hasResults -and -not $State.Busy
    $canApply = $hasResults -and $IsAdmin -and -not $State.Busy -and $State.Game -and $State.Game.Targets.Count -gt 0
    if ($canApply) { $canApply = @($State.Results | Where-Object { $_.Blocked }).Count -gt 0 }
    $btnApply.Enabled = $canApply
    $btnRemove.Enabled = $IsAdmin -and -not $State.Busy
    $btnCheck.Enabled = $IsAdmin -and -not $State.Busy -and -not $State.Monitoring
    $btnMonitor.Enabled = $IsAdmin -and ($State.Monitoring -or -not $State.Busy)
}

function Update-RulesStatus {
    Start-Work -Params @{} -Work {
        $rules = @(Get-ToolRules)
        $addresses = 0
        if ($rules.Count -gt 0) { $addresses = Get-RuleRangeCount $rules }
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
