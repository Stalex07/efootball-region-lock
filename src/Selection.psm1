# Selection: which servers are kept and which are blocked. Pure decisions: it measures nothing
# and changes nothing. Depends on Localization.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot 'Localization.psm1')

# Amazon regions the game talks to for its central services. They are never blocked.
$ProtectedAws = @('ap-northeast-1', 'us-west-2', 'eu-west-1')

function Get-ServerKey($Row) { "$($Row.Provider)/$($Row.Region)" }

function Test-ProtectedRegion($Row) { $Row.Provider -eq 'Amazon' -and $ProtectedAws -contains $Row.Region }

function Test-AlwaysOpen($Row, [string[]]$AlwaysAllow = @()) {
    # Regions that can never be blocked: no data, your AlwaysAllow list, or game services.
    ($null -eq $Row.Ping) -or ($AlwaysAllow -contains $Row.Region) -or (Test-ProtectedRegion $Row)
}

function Get-AutoSelection($Results, [int]$Limit, [int]$MaxCount, [int]$MinCount) {
    # The closest regions: under Limit ms, at most MaxCount (0 = no limit), at least MinCount.
    $allowedKeys = New-Object 'System.Collections.Generic.HashSet[string]'
    $count = 0
    foreach ($row in ($Results | Where-Object { $null -ne $_.Ping -and -not $_.IsZone } | Sort-Object Ping)) {
        $underLimit = ($MaxCount -le 0) -or ($count -lt $MaxCount)
        if (($count -lt $MinCount) -or (($row.Ping -le $Limit) -and $underLimit)) {
            [void]$allowedKeys.Add((Get-ServerKey $row))
            $count++
        }
    }
    # Local Zones (e.g. Lima) are kept on top of the regions, so a nearby zone never pushes a
    # full region out of the list. A zone is kept only if it is under Limit AND no farther
    # than the farthest region kept, so distant zones (e.g. in another continent) stay blocked.
    $zoneLimit = $Limit
    $keptRegionPings = @($Results | Where-Object { -not $_.IsZone -and $allowedKeys.Contains((Get-ServerKey $_)) } | ForEach-Object { $_.Ping })
    if ($keptRegionPings.Count -gt 0) { $zoneLimit = [math]::Min($Limit, ($keptRegionPings | Measure-Object -Maximum).Maximum) }
    foreach ($row in ($Results | Where-Object { $null -ne $_.Ping -and $_.IsZone -and $_.Ping -le $zoneLimit })) {
        [void]$allowedKeys.Add((Get-ServerKey $row))
    }
    ,$allowedKeys
}

function Set-Decisions($Results, $AllowedKeys, [string]$KeptLabel, [string[]]$AlwaysAllow = @()) {
    $blockedLabel = T 'BLOCKED' 'BLOQUEADO'
    foreach ($row in $Results) {
        $key = Get-ServerKey $row
        if ($AllowedKeys.Contains($key)) {
            $row.Decision = $KeptLabel
        } elseif ($AlwaysAllow -contains $row.Region) {
            $row.Decision = T 'ALLOWED (your list)' 'PERMITIDO (tu lista)'
        } elseif (Test-ProtectedRegion $row) {
            $row.Decision = T 'ALLOWED (game services)' 'PERMITIDO (servicios del juego)'
        } elseif ($null -eq $row.Ping) {
            $row.Decision = T 'ALLOWED (no data)' 'PERMITIDO (sin datos)'
        } else {
            $row.Decision = $blockedLabel
        }
        $row.Blocked = ($row.Decision -eq $blockedLabel)
    }
}

function Get-KeptServers($Results, $AllowedKeys) {
    # The chosen servers, closest first.
    @($Results | Where-Object { $AllowedKeys.Contains((Get-ServerKey $_)) } | Sort-Object Ping)
}

Export-ModuleMember -Function Get-ServerKey, Test-ProtectedRegion, Test-AlwaysOpen, Get-AutoSelection, Set-Decisions, Get-KeptServers
