# Firewall: the Windows Firewall rules of this tool, and which IP ranges they block.
# Depends on Core.
#
# The firewall cmdlets do not see the $ErrorActionPreference of this module (only the global
# one), so every call that changes something says -ErrorAction Stop itself. Without it, a rule
# rejected by Windows would go unnoticed.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot 'Core.psm1')

$RuleGroup = 'eFootball Region Lock'
$RuleTag   = 'Created by eFootball Region Lock'   # every rule we create starts its description with this
$ChunkSize = 400

function Get-ToolRules {
    # Only rules this tool created: right group, right name AND our description tag.
    # A rule someone else puts in the same group is never touched.
    @(Get-NetFirewallRule -Group $RuleGroup -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like "$RuleGroup #*" -and $_.Description -like "$RuleTag*" })
}

function Get-ForeignRules {
    # Rules about eFootball that were NOT created by this tool. Only shown, never touched.
    @(Get-NetFirewallRule -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like '*eFootball*' -and $_.Group -ne $RuleGroup -and $_.Action -eq 'Block' })
}

function Get-RulePrograms($Rules) {
    @($Rules | Get-NetFirewallApplicationFilter | Select-Object -ExpandProperty Program | Sort-Object -Unique)
}

function Get-RuleRangeCount($Rules) {
    $addresses = 0
    foreach ($af in ($Rules | Get-NetFirewallAddressFilter)) { $addresses += @($af.RemoteAddress).Count }
    $addresses
}

function Get-BlockRanges($Lists, $Results) {
    # Every official IP range of the blocked regions / zones, validated.
    $blockedGcp = @($Results | Where-Object { $_.Blocked -and $_.Provider -eq 'Google' } | ForEach-Object { $_.Region })
    $blockedAws = @($Results | Where-Object { $_.Blocked -and $_.Provider -eq 'Amazon' } | ForEach-Object { $_.Region })
    $ranges = New-Object 'System.Collections.Generic.HashSet[string]'
    $invalid = 0
    foreach ($p in $Lists.Gcp.prefixes) {
        if ($blockedGcp -contains $p.scope) {
            if ($p.PSObject.Properties['ipv4Prefix']) { if (Test-Cidr $p.ipv4Prefix) { [void]$ranges.Add($p.ipv4Prefix) } else { $invalid++ } }
            if ($p.PSObject.Properties['ipv6Prefix']) { if (Test-Cidr $p.ipv6Prefix) { [void]$ranges.Add($p.ipv6Prefix) } else { $invalid++ } }
        }
    }
    # network_border_group is the region itself for regional ranges and the zone name for Local Zones.
    foreach ($p in $Lists.Aws.prefixes) {
        if ($p.service -eq 'EC2' -and $blockedAws -contains $p.network_border_group) { if (Test-Cidr $p.ip_prefix) { [void]$ranges.Add($p.ip_prefix) } else { $invalid++ } }
    }
    foreach ($p in $Lists.Aws.ipv6_prefixes) {
        if ($p.service -eq 'EC2' -and $blockedAws -contains $p.network_border_group) { if (Test-Cidr $p.ipv6_prefix) { [void]$ranges.Add($p.ipv6_prefix) } else { $invalid++ } }
    }
    [pscustomobject]@{ Ranges = @($ranges | Sort-Object); Invalid = $invalid; Regions = ($blockedGcp.Count + $blockedAws.Count) }
}

function Install-ToolRules($Targets, [string[]]$RangeList, $Kept, [string]$ModeName, [int]$MaxPing, [int]$MaxServers, [int]$MinServers) {
    # Creates the new rules first, and only then removes the old ones. If anything fails
    # half-way, the new rules are rolled back, the old ones stay in place and it throws.
    $oldRules = Get-ToolRules
    $keepText = ($Kept | ForEach-Object {
        $detail = "$($_.Ping) ms"
        if ($_.Location) { $detail = "$($_.Location), $detail" }
        "$($_.Provider) $($_.Region) ($detail)"
    }) -join '; '
    $description = "$RuleTag v$((Get-AppInfo).Version) on $(Get-Date -Format 'yyyy-MM-dd HH:mm'). " +
                   "Mode=$ModeName MaxPing=$MaxPing MaxServers=$MaxServers MinServers=$MinServers. Kept: $keepText"
    $newNames = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($target in $Targets) {
          foreach ($proto in 'UDP', 'TCP') {
            $suffix = ''; if ($proto -eq 'TCP') { $suffix = ' TCP' }
            $part = 0
            for ($i = 0; $i -lt $RangeList.Count; $i += $ChunkSize) {
                $part++
                $chunk = $RangeList[$i..([Math]::Min($i + $ChunkSize - 1, $RangeList.Count - 1))]
                $rule = New-NetFirewallRule -DisplayName "$RuleGroup #$part$suffix" -Group $RuleGroup -Description $description `
                    -Direction Outbound -Action Block -Protocol $proto -RemoteAddress $chunk -ErrorAction Stop @target
                $newNames.Add($rule.Name)
            }
          }
        }
    } catch {
        foreach ($n in $newNames) { Remove-NetFirewallRule -Name $n -ErrorAction SilentlyContinue }
        throw
    }
    if ($oldRules.Count -gt 0) { $oldRules | Remove-NetFirewallRule -ErrorAction Stop }
    [pscustomobject]@{ Created = $newNames.Count; Replaced = $oldRules.Count }
}

function Remove-ToolRules {
    $rules = Get-ToolRules
    if ($rules.Count -gt 0) { $rules | Remove-NetFirewallRule -ErrorAction Stop }
    $rules.Count
}

Export-ModuleMember -Function Get-ToolRules, Get-ForeignRules, Get-RulePrograms, Get-RuleRangeCount, Get-BlockRanges,
    Install-ToolRules, Remove-ToolRules
