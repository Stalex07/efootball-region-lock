# Window / Worker: every slow task runs in its own runspace that loads the same layers.
# A timer picks up the result, so the window never freezes.

$Sync = [hashtable]::Synchronized(@{ Progress = $null; Monitor = $null; StopMonitor = $false })
$State = @{ Jobs = New-Object System.Collections.ArrayList; Busy = $false; Lists = $null; Results = $null; Game = $null; Monitoring = $false }
$LayerPaths = @('Core', 'Localization', 'Data', 'Measurement', 'Selection', 'Game', 'Firewall', 'Match', 'LivePing' |
    ForEach-Object { Join-Path $PSScriptRoot "..\..\$_.psm1" })

function Start-Work([scriptblock]$Work, [hashtable]$Params, [scriptblock]$OnDone) {
    $rs = [RunspaceFactory]::CreateRunspace()
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sync', $Sync)
    $rs.SessionStateProxy.SetVariable('LayerPaths', $LayerPaths)
    $rs.SessionStateProxy.SetVariable('UiLang', $UiLang)
    $rs.SessionStateProxy.SetVariable('WorkParams', $Params)
    $ps = [PowerShell]::Create()
    $ps.Runspace = $rs
    # Global, so it also reaches the Windows cmdlets that the layers call.
    $script = "`$ErrorActionPreference = 'Stop'`n" +
              "foreach (`$layer in `$LayerPaths) { Import-Module `$layer }`n" +
              "Set-Language `$UiLang`n" +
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
