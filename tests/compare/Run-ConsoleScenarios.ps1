# Runs every console mode of ONE version with fake data and writes everything it printed
# (text and colours), did to the firewall, returned and saved. Called by Compare-Baseline.ps1.
param([string]$Root, [string]$OutFile)

$base = @{ AllNear = $false; Admin = $true; Lists = 'ok'; Answers = @(); AnswerIndex = 0; Rules = $true; FailAtRule = 0; Game = $true; Store = $false
           Running = $true; DiesAfter = 0; Ports = @(3074, 60895); NoPktmon = $false; CaptureFails = $false
           Peer = '34.176.17.72'; Packets = 300; Neighbour = '96.0.13.44'; Silent = @(); Pings = @(31, 32, 31, 35, 31, 30) }
$gaps = @(40, 42, -1, 44, 41, 90, 40, -1, -1, 43, 41, 40) + (@(-1) * 12)

$scenarios = @(
    @{ N = 'status';               A = @{ Mode = 'Status' } }
    @{ N = 'status-none';          A = @{ Mode = 'Status' }; C = @{ Rules = $false } }
    @{ N = 'history-none';         A = @{ Mode = 'History' } }
    @{ N = 'remove';               A = @{ Mode = 'Remove' } }
    @{ N = 'remove-none';          A = @{ Mode = 'Remove' }; C = @{ Rules = $false } }
    @{ N = 'not-admin';            A = @{ Mode = 'Apply' }; C = @{ Admin = $false } }
    @{ N = 'dryrun';               A = @{ Mode = 'DryRun' }; C = @{ Admin = $false } }
    @{ N = 'dryrun-30';            A = @{ Mode = 'DryRun'; MaxPing = 30; MaxServers = 3; MinServers = 1 } }
    @{ N = 'dryrun-allow';         A = @{ Mode = 'DryRun'; AlwaysAllow = @('us-east-1', 'europe-west2') } }
    @{ N = 'dryrun-nogame';        A = @{ Mode = 'DryRun' }; C = @{ Game = $false } }
    @{ N = 'dryrun-lists-fail';    A = @{ Mode = 'DryRun' }; C = @{ Lists = 'fail' } }
    @{ N = 'dryrun-lists-short';   A = @{ Mode = 'DryRun' }; C = @{ Lists = 'short' } }
    @{ N = 'apply-nogame';         A = @{ Mode = 'Apply' }; C = @{ Game = $false } }
    @{ N = 'apply-badpath';        A = @{ Mode = 'Apply'; GamePath = @('C:\does-not-exist\x.exe') } }
    @{ N = 'apply-path';           A = @{ Mode = 'Apply'; GamePath = @("$env:SystemRoot\System32\cmd.exe"); Yes = $true } }
    @{ N = 'apply-yes';            A = @{ Mode = 'Apply'; Yes = $true; AlwaysAllow = @('us-east-1') }; C = @{ Store = $true } }
    @{ N = 'apply-default-mode';   A = @{ Yes = $true }; C = @{ Rules = $false; Running = $false } }
    @{ N = 'apply-confirm';        A = @{ Mode = 'Apply' }; C = @{ Answers = @('', 'what', 'S') } }
    @{ N = 'apply-cancel';         A = @{ Mode = 'Apply' }; C = @{ Answers = @('n') } }
    @{ N = 'apply-ask';            A = @{ Mode = 'Apply'; AskSettings = $true }; C = @{ Answers = @('abc', '9', '55', '', 'yes') } }
    @{ N = 'apply-fails';          A = @{ Mode = 'Apply'; Yes = $true }; C = @{ FailAtRule = 4 } }
    @{ N = 'apply-nothing';        A = @{ Mode = 'Apply'; MaxPing = 500; MaxServers = 0 }; C = @{ AllNear = $true } }
    @{ N = 'pick';                 A = @{ Mode = 'Pick' }; C = @{ Answers = @('1 2, 99x 999', '1', '', 's') } }
    @{ N = 'pick-allow';           A = @{ Mode = 'Pick'; AlwaysAllow = @('sa-east-1'); Yes = $true }; C = @{ Answers = @('1 2 3 4 5 6 7 8 9 10', '1 2 3 4 5 6 7 8 9 10', '') } }
    @{ N = 'pick-none';            A = @{ Mode = 'Pick'; MaxPing = 10; MinServers = 1 }; C = @{ Answers = @('1 2', '', 'q') } }
    @{ N = 'match';                A = @{ Mode = 'Match' } }
    @{ N = 'match-poor';           A = @{ Mode = 'Match'; CaptureSeconds = 10 }; C = @{ Pings = @(120, 190, 130, 250) } }
    @{ N = 'match-fair';           A = @{ Mode = 'Match' }; C = @{ Pings = @(80, 82) } }
    @{ N = 'match-estimated';      A = @{ Mode = 'Match' }; C = @{ Peer = '96.0.12.200'; Silent = @('96.0.12.200') } }
    @{ N = 'match-silent';         A = @{ Mode = 'Match' }; C = @{ Peer = '96.0.12.200'; Silent = @('96.0.12.200'); Neighbour = $null } }
    @{ N = 'match-edge';           A = @{ Mode = 'Match' }; C = @{ Peer = '166.117.1.1'; Silent = @('166.117.1.1') } }
    @{ N = 'match-p2p';            A = @{ Mode = 'Match' }; C = @{ Peer = '190.40.1.2' } }
    @{ N = 'match-closed';         A = @{ Mode = 'Match'; ProcessName = 'other' }; C = @{ Running = $false } }
    @{ N = 'match-noports';        A = @{ Mode = 'Match' }; C = @{ Ports = @() } }
    @{ N = 'match-capture-fails';  A = @{ Mode = 'Match' }; C = @{ CaptureFails = $true } }
    @{ N = 'match-menus';          A = @{ Mode = 'Match' }; C = @{ Packets = 5 } }
    @{ N = 'match-lists-fail';     A = @{ Mode = 'Match' }; C = @{ Lists = 'fail' } }
    @{ N = 'match-nopktmon';       A = @{ Mode = 'Match' }; C = @{ NoPktmon = $true } }
    @{ N = 'monitor';              A = @{ Mode = 'Monitor' }; C = @{ Pings = $gaps } }
    @{ N = 'monitor-long';         A = @{ Mode = 'Monitor' }; C = @{ DiesAfter = 45; Pings = @(40, 42, -1, 44, 41, 90, 40) } }
    @{ N = 'monitor-estimated';    A = @{ Mode = 'Monitor' }; C = @{ Peer = '96.0.12.200'; Silent = @('96.0.12.200'); DiesAfter = 5 } }
    @{ N = 'monitor-too-short';    A = @{ Mode = 'Monitor' }; C = @{ DiesAfter = 2 } }
    @{ N = 'history';              A = @{ Mode = 'History' } }
)

$global:Cmp = [pscustomobject]$base
. "$PSScriptRoot\Mocks.ps1"
$data = Join-Path $env:LOCALAPPDATA 'eFootball Region Lock'
$out = New-Object System.Text.StringBuilder

foreach ($lang in 'es', 'en') {
    if (Test-Path -LiteralPath $data) { Remove-Item -LiteralPath $data -Recurse -Force }
    foreach ($s in $scenarios) {
        $cfg = $base.Clone(); if ($s.C) { foreach ($k in $s.C.Keys) { $cfg[$k] = $s.C[$k] } }
        $global:Cmp = [pscustomobject]$cfg; $global:CmpCreated = 0; $global:CmpAlive = 0
        [IO.File]::WriteAllText($env:CMP_LOG, '')
        [void]$out.AppendLine("######## $($s.N) [$lang]")
        $splat = $s.A; $global:LASTEXITCODE = 0
        try {
            & (Join-Path $Root 'eFootball-RegionLock.ps1') @splat -Lang $lang *>&1 | ForEach-Object {
                if ($_ -is [Management.Automation.InformationRecord] -and $_.MessageData -is [Management.Automation.HostInformationMessage]) {
                    $m = $_.MessageData; [void]$out.AppendLine(("[{0}{1}] {2}" -f $m.ForegroundColor, $(if ($m.NoNewLine) { ' +' }), $m.Message))
                } else { [void]$out.AppendLine("[OUTPUT $($_.GetType().Name)] $_") }
            }
        } catch { [void]$out.AppendLine("[THROWN] $($_.Exception.Message)") }
        [void]$out.AppendLine("[EXIT] $global:LASTEXITCODE")
        [void]$out.AppendLine([IO.File]::ReadAllText($env:CMP_LOG))
        if (Test-Path -LiteralPath $data) {
            foreach ($f in Get-ChildItem -LiteralPath $data -File | Sort-Object Name) { [void]$out.AppendLine("[FILE $($f.Name)]"); [void]$out.AppendLine([IO.File]::ReadAllText($f.FullName)) }
        }
    }
}
[IO.File]::WriteAllText($OutFile, $out.ToString())
