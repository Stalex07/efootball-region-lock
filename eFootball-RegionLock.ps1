#Requires -Version 5.1
<#
.SYNOPSIS
    eFootball Region Lock - keeps eFootball online matches on servers close to you.
    Powered by @mrstalex.

.DESCRIPTION
    Measures your latency to every Google Cloud and Amazon Web Services region,
    and to every Amazon Local Zone (small AWS sites in cities such as Lima),
    keeps the closest ones and blocks the rest in Windows Firewall.

    The rules apply ONLY to eFootball.exe and ONLY to outbound traffic to the
    far-away servers, both UDP and TCP (when UDP is blocked the game falls back to TCP,
    so both are needed). Login, menus, the store and every other program on
    your PC keep working normally.

    It also includes match tools: check which server the current match uses
    (with ping, jitter and packet loss), a live monitor and a local match history.

    It never touches the game: no game files, no memory reading, no injection,
    and it never changes, delays or drops match packets.

    Never blocked:
      - Amazon regions the game talks to for its central services
        (ap-northeast-1 Tokyo, us-west-2 Oregon, eu-west-1 Ireland).
      - Amazon edge servers and Global Accelerator addresses (166.117.x.x).
      - Google "global" services.
      - Any region or Local Zone whose latency could not be measured.

    Amazon Local Zones that are close (under MaxPing) are kept on top of the
    regions, so they do not use up MaxServers. Far Local Zones are blocked.

.PARAMETER Mode
    Apply   : measure, then create the firewall rules (default).
    DryRun  : measure and show what would be blocked. Changes nothing.
    Pick    : measure, then choose by hand which regions to keep.
    Match   : during a match, show which server it uses (ping, jitter, loss).
    Monitor : during a match, live ping / jitter / loss line until a key is pressed.
    History : show the matches saved by Match and Monitor.
    Remove  : delete every rule created by this tool.
    Status  : show the rules currently in place.
    Library : only load the functions (used by the window, eFootball-RegionLock-GUI.ps1).

.PARAMETER MaxPing
    Highest estimated latency (ms) a region may have to stay allowed. Default 100.

.PARAMETER MaxServers
    Keep at most this many regions (the closest ones). 0 = no limit. Default 4.

.PARAMETER MinServers
    Always keep at least this many regions, even if they exceed MaxPing,
    so you can still find matches. Default 2.

.PARAMETER GamePath
    Path(s) to eFootball.exe. Detected automatically for Steam and the Xbox app (Microsoft Store) if omitted.

.PARAMETER AlwaysAllow
    Region codes that must never be blocked, e.g. southamerica-east1, sa-east-1.

.PARAMETER AskSettings
    Ask for MaxPing and MaxServers interactively (used by Run.bat option 3).
    Only whole numbers inside the allowed range are accepted.

.PARAMETER CaptureSeconds
    Match / Monitor: how many seconds of the game's traffic headers to look at. Default 6.

.PARAMETER ProcessName
    Match / Monitor: process to inspect. Default eFootball. Only change it for testing.

.EXAMPLE
    .\eFootball-RegionLock.ps1 -Mode DryRun

.EXAMPLE
    .\eFootball-RegionLock.ps1 -MaxPing 80 -MaxServers 3

.EXAMPLE
    .\eFootball-RegionLock.ps1 -Mode Match
#>
[CmdletBinding()]
param(
    [ValidateSet('Apply', 'DryRun', 'Pick', 'Match', 'Monitor', 'History', 'Remove', 'Status', 'Library')]
    [string]$Mode = 'Apply',

    [ValidateRange(10, 500)]
    [int]$MaxPing = 100,

    [ValidateRange(0, 50)]
    [int]$MaxServers = 4,

    [ValidateRange(1, 10)]
    [int]$MinServers = 2,

    [string[]]$GamePath,

    [string[]]$AlwaysAllow = @(),

    [ValidateSet('auto', 'en', 'es')]
    [string]$Lang = 'auto',

    [switch]$AskSettings,

    [ValidateRange(3, 30)]
    [int]$CaptureSeconds = 6,

    [ValidatePattern('^[A-Za-z0-9_.-]+$')]
    [string]$ProcessName = 'eFootball',

    [switch]$Yes
)

$ErrorActionPreference = 'Stop'

# This file only reads the parameters and starts the right mode. The work is done by the
# layers in src\ (Core, Localization, Data, Measurement, Selection, Game, Firewall, Match, LivePing)
# and the text is shown by src\UI\Console.psm1. Paths start at this file, so the tool works
# from any folder.
$src = Join-Path $PSScriptRoot 'src'
Import-Module (Join-Path $src 'Localization.psm1') -Scope Local
Set-Language $Lang

if ($Mode -eq 'Library') {
    foreach ($layer in 'Core', 'Data', 'Measurement', 'Selection', 'Game', 'Firewall', 'Match', 'LivePing') {
        Import-Module (Join-Path $src "$layer.psm1") -Scope Local
    }
    return
}

Import-Module (Join-Path $src 'UI\Console.psm1') -Scope Local
Show-Banner
if (-not (Test-ModeAllowed $Mode)) { exit 1 }

$exitCode = switch ($Mode) {
    'Status'  { Invoke-StatusMode }
    'History' { Invoke-HistoryMode }
    'Remove'  { Invoke-RemoveMode }
    { $_ -in 'Match', 'Monitor' } { Invoke-MatchMode $Mode $ProcessName $CaptureSeconds }
    { $_ -in 'Apply', 'DryRun', 'Pick' } {
        Invoke-RegionMode $Mode -MaxPing $MaxPing -MaxServers $MaxServers -MinServers $MinServers `
            -GamePath $GamePath -AlwaysAllow $AlwaysAllow -AskSettings:$AskSettings -Yes:$Yes
    }
}
exit $exitCode
