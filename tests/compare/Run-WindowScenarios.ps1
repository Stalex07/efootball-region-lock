# Opens the window of ONE version off screen with fake data, presses its buttons and writes down
# every control (text, position, colours, font), a hash of the pixels and what was done to the
# firewall. Called by Compare-Baseline.ps1, always on a patched temporary copy (see there).
param([string]$Root, [string]$OutFile, [string]$Lang, [switch]$NotAdmin)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
public static class FakeBox {
    public static string Log = ""; public static string Answer = "Yes";
    public static System.Windows.Forms.DialogResult Show(string text, string title, string buttons, string icon) {
        Log += "BOX [" + title + "|" + buttons + "|" + icon + "] " + text + "\r\n";
        return (System.Windows.Forms.DialogResult)System.Enum.Parse(typeof(System.Windows.Forms.DialogResult), Answer);
    }
}
'@
$global:CmpBase = @{ AllNear = $false; Admin = (-not $NotAdmin); Lists = 'ok'; Answers = @(); AnswerIndex = 0; Rules = $true; FailAtRule = 0; Game = $true; Store = $false
                     Running = $true; DiesAfter = 0; Ports = @(3074); NoPktmon = $false; CaptureFails = $false
                     Peer = '34.176.17.72'; Packets = 300; Neighbour = '96.0.13.44'; Silent = @(); Pings = @(31, 32, 31, 35, 31, 30) }
function global:Set-Config([hashtable]$Change = @{}) {
    # The background jobs read the file, the window itself the variable.
    $c = $global:CmpBase.Clone(); foreach ($k in $Change.Keys) { $c[$k] = $Change[$k] }
    $global:Cmp = [pscustomobject]$c; $global:CmpCreated = 0
    $global:Cmp | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $env:CMP_CFG -Encoding UTF8
}
Set-Config
. "$PSScriptRoot\Mocks.ps1"
[IO.File]::WriteAllText($env:CMP_LOG, '')

$global:CmpOut = New-Object System.Text.StringBuilder
$global:CmpData = Join-Path $env:LOCALAPPDATA 'eFootball Region Lock'

$probe = {
    function Add-Out([string]$Text) { [void]$global:CmpOut.AppendLine($Text) }
    function Get-Hex($Color) { '{0:x8}' -f $Color.ToArgb() }
    function Write-Control($Ctl, [int]$Depth) {
        if ($chkLive -and $Ctl -eq $chkLive) { return }      # new after v2.0.2
        Add-Out ('{0}{1} "{2}" {3} fore={4} back={5} font={6}/{7}/{8} on={9} vis={10} dock={11}' -f (' ' * $Depth), $Ctl.GetType().Name, $Ctl.Text, $Ctl.Bounds,
            (Get-Hex $Ctl.ForeColor), (Get-Hex $Ctl.BackColor), $Ctl.Font.Name, $Ctl.Font.Size, $Ctl.Font.Style, $Ctl.Enabled, $Ctl.Visible, $Ctl.Dock)
        if ($Ctl -is [Windows.Forms.DataGridView]) {
            Add-Out ('  COLUMNS ' + ((@($Ctl.Columns) | ForEach-Object { "$($_.Name):$($_.HeaderText):$($_.FillWeight)" }) -join '|'))
            foreach ($row in $Ctl.Rows) {
                Add-Out ('  ROW ' + ((@($row.Cells) | ForEach-Object { "$($_.Value)" }) -join '|') + " fore=$(Get-Hex $row.DefaultCellStyle.ForeColor) ro=$($row.Cells[0].ReadOnly)")
            }
            return
        }
        foreach ($c in $Ctl.Controls) { Write-Control $c ($Depth + 1) }
    }
    function Wait-Jobs {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        do { [Windows.Forms.Application]::DoEvents(); [Threading.Thread]::Sleep(20) } while (($State.Jobs.Count -gt 0 -or $State.Busy) -and $sw.Elapsed.TotalSeconds -lt 60)
        if ($State.Jobs.Count -gt 0) { Add-Out 'TIMEOUT: jobs still running' }
    }
    function Write-Step([string]$Name) {
        Wait-Jobs
        Add-Out "######## $Name"
        Add-Out "TITLE $($form.Text) $($form.ClientSize) min=$($form.MinimumSize)"
        foreach ($c in $form.Controls) { Write-Control $c 0 }
        # Which control holds the keyboard focus depends on timing; its dotted frame is not a difference.
        $form.ActiveControl = $null; $grid.CurrentCell = $null; $histGrid.CurrentCell = $null; [Windows.Forms.Application]::DoEvents()
        $bmp = Microsoft.PowerShell.Utility\New-Object Drawing.Bitmap($body.Width, $body.Height)
        $body.DrawToBitmap($bmp, (Microsoft.PowerShell.Utility\New-Object Drawing.Rectangle(0, 0, $body.Width, $body.Height)))
        $ms = Microsoft.PowerShell.Utility\New-Object IO.MemoryStream; $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Bmp); $bmp.Dispose()
        Add-Out ('PIXELS ' + [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash($ms.ToArray())))
        Add-Out ([FakeBox]::Log); [FakeBox]::Log = ''
        # Two background jobs can overlap, so the order of their log lines means nothing.
        Add-Out ((@([IO.File]::ReadAllLines($env:CMP_LOG)) | Sort-Object) -join "`r`n"); [IO.File]::WriteAllText($env:CMP_LOG, '')
        if (Test-Path -LiteralPath $global:CmpData) {
            foreach ($f in Get-ChildItem -LiteralPath $global:CmpData -File | Sort-Object Name) { Add-Out "[FILE $($f.Name)]"; Add-Out ([IO.File]::ReadAllText($f.FullName)) }
        }
    }
    function Invoke-Tick {
        $m = $timer.GetType().GetMethod('OnTick', [Reflection.BindingFlags]'Instance,NonPublic')
        $m.Invoke($timer, @([EventArgs]::Empty))
    }

    $form.StartPosition = 'Manual'; $form.Location = Microsoft.PowerShell.Utility\New-Object Drawing.Point(-4000, -4000); $form.ShowInTaskbar = $false
    # The live ping switch did not exist in v2.0.2: hide it and compare everything else.
    if ($chkLive) { $chkLive.Visible = $false }
    $form.Show(); Write-Step 'opened'
    $btnMeasure.PerformClick(); Write-Step 'measured'
    if ($global:Cmp.Admin) {
        $numPing.Value = 50; Write-Step 'max ping 50'
        $numPing.Value = 500; $numCount.Value = 0; Write-Step 'no limits'
        $numPing.Value = 100; $numCount.Value = 4; $grid.Rows[0].Cells['Use'].Value = $false; $grid.Rows[12].Cells['Use'].Value = $true; Write-Step 'by hand'
        [FakeBox]::Answer = 'No'; $btnApply.PerformClick(); $btnRemove.PerformClick(); Write-Step 'said no'
        [FakeBox]::Answer = 'Yes'; $btnApply.PerformClick(); Write-Step 'applied'
        Set-Config @{ FailAtRule = 3; Running = $false }; $btnApply.PerformClick(); Write-Step 'apply fails'
        Set-Config; $btnAuto.PerformClick(); $btnRemove.PerformClick(); Write-Step 'removed'
        foreach ($row in $grid.Rows) { if (-not $row.Cells['Use'].ReadOnly) { $row.Cells['Use'].Value = $false } }
        $btnApply.PerformClick(); Write-Step 'nothing ticked'

        $navMatch.PerformClick(); Write-Step 'match page'
        $n = 0
        foreach ($c in @{}, @{ Pings = @(80, 82) }, @{ Pings = @(120, 190, 130) }, @{ Peer = '96.0.12.200'; Silent = @('96.0.12.200') }, @{ Peer = '190.40.1.2' },
                       @{ Peer = '166.117.1.1'; Silent = @('166.117.1.1') }, @{ Running = $false }, @{ Ports = @() }, @{ Packets = 5 }, @{ Lists = 'fail' }, @{ NoPktmon = $true }, @{ CaptureFails = $true }) {
            $n++; Set-Config $c; $btnCheck.PerformClick(); Write-Step "check $n"
        }
        foreach ($c in @{ DiesAfter = 20; Pings = @(40, 42, -1, 44, 41, 90) }, @{ Pings = (@(40, 41, 42, 43) + @(-1) * 12) }, @{ DiesAfter = 2 },
                       @{ Peer = '96.0.12.200'; Silent = @('96.0.12.200'); DiesAfter = 6 }, @{ Packets = 5 }) {
            $n++; Set-Config $c; $btnMonitor.PerformClick(); Write-Step "monitor $n"
        }
        Set-Config
        $info = [pscustomobject]@{ TypeText = 'x'; Cloud = 'y'; Where = 'z' }
        foreach ($est in $false, $true) {
            $State.Monitoring = $true
            $Sync.Monitor = @{ Info = $info; Estimated = $est; Stats = [pscustomobject]@{ Ping = 40; Jitter = 3; Loss = 0; Now = 41.0 } }
            Invoke-Tick; $State.Monitoring = $false; $Sync.Monitor = $null; Write-Step "monitor running $est"
        }
        $Sync.Progress = @{ Done = 5; Total = 160; Label = 'Amazon: x' }; Invoke-Tick; $Sync.Progress = $null; Write-Step 'progress'
    }
    $navHistory.PerformClick(); Write-Step 'history'
    $btnHistRefresh.PerformClick()
    [FakeBox]::Answer = 'No'; $btnHistClear.PerformClick(); Write-Step 'history kept'
    [FakeBox]::Answer = 'Yes'; $btnHistClear.PerformClick(); Write-Step 'history deleted'
    $btnHistClear.PerformClick()
    $navServers.PerformClick()
    Set-Config @{ Lists = 'fail' }; $btnMeasure.PerformClick(); Write-Step 'measure fails'
    Set-Config @{ Game = $false; Rules = $false }; $btnMeasure.PerformClick(); Update-RulesStatus; Write-Step 'no game'
    # The saved measurement, as if the window was opened again 25 minutes / 3 hours later.
    $file = Join-Path $global:CmpData 'last-measurement.json'; $json = [IO.File]::ReadAllText($file)
    foreach ($date in '2026-01-02T02:39:05', '2026-01-02T00:01:05', '2025-12-30T00:00:00') {
        Set-Config; [IO.File]::WriteAllText($file, ($json -replace '"Date":\s*"[^"]*"', "`"Date`":  `"$date`""))
        $r = Open-SavedMeasurement; Write-Step "saved $date $r"
    }
    $form.Close()
}

if (Test-Path -LiteralPath $global:CmpData) { Remove-Item -LiteralPath $global:CmpData -Recurse -Force }
. (Join-Path $Root 'eFootball-RegionLock-GUI.ps1') -NoShow -Lang $Lang
# v2.0.2 keeps everything in the script itself; the new version keeps it inside the Window module.
$window = Get-Module Window
if ($window) { & $window $probe } else { . $probe }
[IO.File]::WriteAllText($OutFile, $global:CmpOut.ToString())
