# UI / Window: the graphical version. It shows and calls the layers below; it decides nothing.
# Depends on every other layer. Split by page in the Window folder; the controls and the state
# are variables of this module, so every part sees them.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Import-Module (Join-Path $PSScriptRoot '..\Core.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Localization.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Data.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Measurement.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Selection.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Game.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Firewall.psm1')
Import-Module (Join-Path $PSScriptRoot '..\Match.psm1')

$Settings = Get-DefaultSettings
$IsAdmin = Test-Admin
$UiLang = 'auto'

. (Join-Path $PSScriptRoot 'Window\Theme.ps1')
. (Join-Path $PSScriptRoot 'Window\Worker.ps1')
. (Join-Path $PSScriptRoot 'Window\Layout.ps1')
. (Join-Path $PSScriptRoot 'Window\Servers.ps1')
. (Join-Path $PSScriptRoot 'Window\Live.ps1')
. (Join-Path $PSScriptRoot 'Window\Match.ps1')
. (Join-Path $PSScriptRoot 'Window\History.ps1')

function Update-Progress {
    $p = $Sync.Progress
    if ($p) {
        $progress.Style = 'Continuous'; $progress.Maximum = $p.Total; $progress.Value = [Math]::Min($p.Done, $p.Total)
        $statusText.ForeColor = $Col.Dim
        $statusText.Text = (T 'Measuring {0} of {1}  ·  {2}' 'Midiendo {0} de {1}  ·  {2}') -f $p.Done, $p.Total, $p.Label
    }
}

function Initialize-Window([string]$Lang) {
    # Builds the window without showing it.
    $script:UiLang = $Lang
    Set-Language $Lang

    Initialize-Layout
    Initialize-ServersPage
    Initialize-MatchPage
    Initialize-HistoryPage
    Join-Layout

    $script:timer = New-Object Windows.Forms.Timer
    $timer.Interval = 200
    $timer.add_Tick({
        Update-Progress
        Update-LiveMonitor
        Update-LivePing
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
        Stop-LivePing
        $Sync.StopMonitor = $true
        $timer.Stop()
        foreach ($job in @($State.Jobs)) { try { $job.Ps.Stop(); $job.Ps.Dispose(); $job.Rs.Dispose() } catch { } }
        if (-not $State.MatchJob) { return }
        # A match check may have been capturing: make sure no pktmon capture is left running.
        Stop-PacketCapture
    })
}

function Show-Window {
    [void]$form.ShowDialog()
    $form.Dispose()
}

Export-ModuleMember -Function Initialize-Window, Show-Window
