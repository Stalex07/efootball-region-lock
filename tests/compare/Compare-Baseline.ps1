#Requires -Version 5.1
<#
.SYNOPSIS
    Proves that the current code behaves exactly like a published version (v2.0.2 by default).

.DESCRIPTION
    Runs both versions with the same made-up latencies, firewall, game, clock and answers, and
    compares everything they print, save and do. It never touches the real firewall, pktmon or
    your match history. It only downloads the official IP lists once, so both use the same copy.

    Exits with 1 and shows the first differences if anything is not identical.

.PARAMETER Only
    Console, Window, Texts or Functions. Default: all of them.
#>
[CmdletBinding()]
param(
    [string]$Baseline = 'v2.0.2',
    [ValidateSet('Console', 'Window', 'Texts', 'Functions')]
    [string[]]$Only = @('Console', 'Window', 'Texts', 'Functions'),
    [string]$WorkDir = (Join-Path $env:TEMP 'efrl-compare')
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$old = Join-Path $WorkDir "old-$Baseline"; $new = Join-Path $WorkDir 'new'; $data = Join-Path $WorkDir 'data'; $failed = $false
New-Item -ItemType Directory -Force -Path $WorkDir, $data | Out-Null

# --- patched temporary copies of both versions
foreach ($d in $old, $new) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force } }
$zip = Join-Path $WorkDir 'old.zip'
& git -C $repo archive --format=zip -o $zip $Baseline
if ($LASTEXITCODE -ne 0) { throw "git archive failed for $Baseline" }
Expand-Archive -LiteralPath $zip -DestinationPath $old -Force
New-Item -ItemType Directory -Path $new | Out-Null
Copy-Item "$repo\*.ps1" $new
if (Test-Path "$repo\src") { Copy-Item "$repo\src" $new -Recurse }

function Get-Sources([string]$Root) { Get-ChildItem -LiteralPath $Root -Recurse -Include *.ps1, *.psm1 -File | Where-Object { $_.FullName -notmatch '\\tests\\' } }

if (-not (Test-Path "$data\aws.json")) {
    [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
    Invoke-WebRequest -UseBasicParsing 'https://www.gstatic.com/ipranges/cloud.json' -OutFile "$data\gcp.json"
    Invoke-WebRequest -UseBasicParsing 'https://ip-ranges.amazonaws.com/ip-ranges.json' -OutFile "$data\aws.json"
}

function Show-Difference([string]$What, [string]$A, [string]$B) {
    $x = [IO.File]::ReadAllLines($A); $y = [IO.File]::ReadAllLines($B)
    $count = 0; $section = ''
    for ($i = 0; $i -lt [Math]::Max($x.Count, $y.Count); $i++) {
        if ($i -lt $x.Count -and $x[$i] -like '########*') { $section = $x[$i] }
        $l = $null; $r = $null; if ($i -lt $x.Count) { $l = $x[$i] }; if ($i -lt $y.Count) { $r = $y[$i] }
        if ($l -cne $r) {
            $count++
            if ($count -le 5) { Write-Host "  $section line $($i + 1)"; Write-Host "    old: $l" -ForegroundColor Yellow; Write-Host "    new: $r" -ForegroundColor Red }
        }
    }
    if ($count -or $x.Count -lt 50) { $script:failed = $true; Write-Host "DIFFERENT  $What ($count of $($x.Count) lines)" -ForegroundColor Red }
    else { Write-Host "identical  $What ($($x.Count) lines)" -ForegroundColor Green }
}

function Invoke-Version([string]$Script, [string]$Root, [string]$OutFile, [string[]]$Extra) {
    # The old version never changes: its result is reused until these test scripts or the lists change.
    if ($Root -eq $old -and (Test-Path -LiteralPath $OutFile)) {
        $newest = (Get-ChildItem "$PSScriptRoot\*.ps1", "$data\*.json" | Measure-Object LastWriteTime -Maximum).Maximum
        if ((Get-Item -LiteralPath $OutFile).LastWriteTime -gt $newest) { return }
    }
    $saved = $env:LOCALAPPDATA
    $sandbox = Join-Path $WorkDir 'appdata'
    New-Item -ItemType Directory -Force -Path $sandbox | Out-Null
    if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile }
    try {
        $env:LOCALAPPDATA = $sandbox; $env:CMP_DATA = $data; $env:CMP_LOG = Join-Path $WorkDir 'log.txt'; $env:CMP_CFG = Join-Path $WorkDir 'cfg.json'
        $ErrorActionPreference = 'Continue'
        & powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "$PSScriptRoot\$Script" -Root $Root -OutFile $OutFile @Extra 2>&1 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray }
    } finally { $env:LOCALAPPDATA = $saved; $ErrorActionPreference = 'Stop' }
    if (-not (Test-Path -LiteralPath $OutFile)) { throw "$Script produced nothing for $Root" }
}

if ($Only -contains 'Console') {
    foreach ($v in @($old, 'old'), @($new, 'new')) { Invoke-Version 'Run-ConsoleScenarios.ps1' $v[0] "$WorkDir\console-$($v[1]).txt" }
    Show-Difference 'console: every mode, es + en' "$WorkDir\console-old.txt" "$WorkDir\console-new.txt"
}

if ($Only -contains 'Window') {
    # Message boxes would wait for a click and background jobs would use the real network, so in the
    # temporary copies the boxes are answered automatically and every job loads the fakes first.
    $seed = ". '$PSScriptRoot\Mocks.ps1'".Replace("'", "''")
    foreach ($root in $old, $new) {
        $hits = 0
        foreach ($f in Get-Sources $root) {
            $t = [IO.File]::ReadAllText($f.FullName); $u = $t.Replace('[Windows.Forms.MessageBox]::Show(', '[FakeBox]::Show(')
            if ($u.Contains('$rs.Open()')) { $hits++; $u = $u.Replace('$rs.Open()', "`$rs.Open(); `$p0 = [PowerShell]::Create(); `$p0.Runspace = `$rs; [void]`$p0.AddScript('$seed').Invoke(); `$p0.Dispose()") }
            if ($u -cne $t) { [IO.File]::WriteAllText($f.FullName, $u, (New-Object Text.UTF8Encoding($true))) }
        }
        if ($hits -ne 1) { throw "expected one place that opens job runspaces in $root, found $hits" }
    }
    foreach ($run in @('es'), @('en'), @('es', '-NotAdmin')) {
        $tag = $run -join ''
        foreach ($v in @($old, 'old'), @($new, 'new')) { Invoke-Version 'Run-WindowScenarios.ps1' $v[0] "$WorkDir\window-$tag-$($v[1]).txt" (@('-Lang') + $run) }
        Show-Difference "window: every button, $($run -join ' ')" "$WorkDir\window-$tag-old.txt" "$WorkDir\window-$tag-new.txt"
    }
}

if ($Only -contains 'Texts') {
    # Every English + Spanish pair given to T / Say, also inside code kept in strings.
    function Get-Texts([string]$Root) {
        $set = New-Object 'System.Collections.Generic.SortedSet[string]' ([StringComparer]::Ordinal)
        $scan = {
            param($Ast)
            foreach ($c in $Ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true)) {
                if ($c.GetCommandName() -cin 'T', 'Say') { [void]$set.Add(((@($c.CommandElements) | Select-Object -Skip 1 -First 2 | ForEach-Object { $_.Extent.Text }) -join '  ==  ').Replace("`r", '')) }
            }
            foreach ($h in $Ast.FindAll({ $args[0] -is [Management.Automation.Language.StringConstantExpressionAst] -and $args[0].StringConstantType -eq 'SingleQuotedHereString' }, $true)) {
                & $scan ([Management.Automation.Language.Parser]::ParseInput($h.Value, [ref]$null, [ref]$null))
            }
        }
        foreach ($f in Get-Sources $Root) { & $scan ([Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)) }
        , $set
    }
    $a = Get-Texts $old; $b = Get-Texts $new
    $lost = @($a | Where-Object { -not $b.Contains($_) }); $added = @($b | Where-Object { -not $a.Contains($_) })
    Write-Host ("texts      {0} in {1}, {2} now; missing {3}, new {4}" -f $a.Count, $Baseline, $b.Count, $lost.Count, $added.Count) -ForegroundColor $(if ($lost.Count + $added.Count) { 'Yellow' } else { 'Green' })
    $lost | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }; $added | ForEach-Object { Write-Host "  + $_" -ForegroundColor Cyan }
}

if ($Only -contains 'Functions') {
    # Which functions were moved without touching a single character, and which were changed.
    function Get-Functions([string]$Root) {
        $h = @{}
        foreach ($f in Get-Sources $Root) {
            foreach ($d in [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null).FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                $h[$d.Name] = ($d.Extent.Text -replace '\s+', ' ')
            }
        }
        $h
    }
    $a = Get-Functions $old; $b = Get-Functions $new
    $same = @($a.Keys | Where-Object { $b[$_] -ceq $a[$_] }); $changed = @($a.Keys | Where-Object { $b.ContainsKey($_) -and $b[$_] -cne $a[$_] } | Sort-Object)
    Write-Host ("functions  {0} unchanged" -f $same.Count)
    Write-Host ("  changed: " + ($changed -join ', '))
    Write-Host ("  removed: " + ((@($a.Keys | Where-Object { -not $b.ContainsKey($_) }) | Sort-Object) -join ', '))
    Write-Host ("  new:     " + ((@($b.Keys | Where-Object { -not $a.ContainsKey($_) }) | Sort-Object) -join ', '))
}

if ($failed) { exit 1 }
