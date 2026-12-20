# Fakes shared by the old and the new version while they are being compared.
# They are GLOBAL ALIASES on purpose: an alias wins over a function or a cmdlet everywhere,
# so the same fake is used by plain scripts (v2.0.2) and from inside modules (new version).
# Nothing here touches the network, the firewall, pktmon or the real clock.

if (-not $global:Cmp) { $global:Cmp = Get-Content -LiteralPath $env:CMP_CFG -Raw | ConvertFrom-Json }

function global:Write-CmpLog([string]$Text) {
    # The window writes here from several background jobs at once.
    $mutex = Microsoft.PowerShell.Utility\New-Object Threading.Mutex($false, 'efrl-compare-log')
    [void]$mutex.WaitOne()
    try { [IO.File]::AppendAllText($env:CMP_LOG, $Text + "`r`n") } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

function global:Fake-TestAdmin { [bool]$global:Cmp.Admin }

function global:Fake-GetDate([string]$Format) {
    $d = [datetime]'2026-01-02T03:04:05'
    if ($Format) { $d.ToString($Format) } else { $d }
}

function global:Fake-StartSleep { }

function global:Fake-InvokeRestMethod([string]$Uri, [int]$TimeoutSec) {
    Write-CmpLog "GET $Uri timeout=$TimeoutSec"
    if ($global:Cmp.Lists -eq 'fail') { throw 'fake network error' }
    if ($global:Cmp.Lists -eq 'short') { return [pscustomobject]@{ prefixes = @(1, 2, 3) } }
    $name = 'aws.json'; if ($Uri -like '*gstatic*') { $name = 'gcp.json' }
    [IO.File]::ReadAllText((Join-Path $env:CMP_DATA $name)) | ConvertFrom-Json
}

function global:Get-FakePing($Target) {
    # Stable made-up latency per server; the South American ones are like the author's real ones.
    if ($global:Cmp.AllNear) { return 50 }
    $known = @{ 'us-east-1-lim-1' = 1; 'southamerica-west1' = 32; 'us-east-1-scl-1' = 34; 'sa-west-1' = 41; 'us-east-1-bue-1' = 52
                'us-east-1-mia-1' = 66; 'sa-east-1' = 82; 'southamerica-east1' = 85 }
    if ($known.ContainsKey($Target.Region)) { return $known[$Target.Region] }
    $sum = 0; foreach ($ch in $Target.Region.ToCharArray()) { $sum = ($sum * 31 + [int]$ch) % 9973 }
    if ($sum % 9 -eq 0) { return $null }
    90 + $sum % 260
}

function global:Fake-MeasureAllTargets($Targets, [scriptblock]$OnProgress) {
    $n = 0; $total = @($Targets).Count
    $rows = foreach ($t in $Targets) {
        $n++
        if ($OnProgress) { & $OnProgress $n $total "$($t.Provider) $($t.Region)" }
        Write-CmpLog "MEASURE $($t.Provider)|$($t.Region)|$($t.Location)|$($t.IsZone)|$($t.Cidrs -join ',')"
        $ping = Get-FakePing $t
        $jit = $null; if ($null -ne $ping) { $jit = $ping % 40 }
        [pscustomobject]@{ Provider = $t.Provider; Region = $t.Region; Location = $t.Location; Ping = $ping; Jitter = $jit; IsZone = $t.IsZone; Decision = ''; Blocked = $false }
    }
    ,@($rows)
}

function global:Fake-WriteProgress([string]$Activity, [string]$Status, [int]$PercentComplete, [switch]$Completed) {
    Write-CmpLog "PROGRESS $Activity|$Status|$PercentComplete|$Completed"
}

function global:Fake-OutHost {
    param([Parameter(ValueFromPipeline = $true)]$InputObject)
    begin { $all = @() } process { $all += $InputObject } end { Write-Host ($all | Out-String -Width 220) }
}

function global:Fake-ReadHost([string]$Prompt) {
    $i = [int]$global:Cmp.AnswerIndex; $global:Cmp.AnswerIndex = $i + 1
    $answer = @($global:Cmp.Answers)[$i]
    if ($i -ge @($global:Cmp.Answers).Count) { throw "no more fake answers for: $Prompt" }
    Write-Host "PROMPT <$Prompt> ANSWER <$answer>"
    $answer
}

# --- firewall
function global:New-FakeRule([string]$Name, [string]$Group, [string]$Description) {
    [pscustomobject]@{ Name = "id-$Name"; DisplayName = $Name; Group = $Group; Description = $Description; Direction = 'Outbound'; Action = 'Block' }
}
function global:Fake-GetNetFirewallRule([string]$Group, $ErrorAction) {
    Write-CmpLog "FW-GET group=$Group"
    if (-not $global:Cmp.Rules) { return }
    $tag = 'Created by eFootball Region Lock v2.0.2 on 2026-01-01 00:00. Mode=Apply'
    New-FakeRule 'eFootball Region Lock #1' 'eFootball Region Lock' $tag
    New-FakeRule 'eFootball Region Lock #1 TCP' 'eFootball Region Lock' $tag
    New-FakeRule 'eFootball Region Lock #9' 'eFootball Region Lock' 'made by someone else'
    if (-not $Group) { New-FakeRule 'my eFootball rule' 'other' 'x' }
}
function global:Fake-GetNetFirewallAddressFilter {
    param([Parameter(ValueFromPipeline = $true)]$Rule) process { [pscustomobject]@{ RemoteAddress = @('1.0.0.0/8', '2.0.0.0/8', '3.0.0.0/8') } }
}
function global:Fake-GetNetFirewallApplicationFilter {
    param([Parameter(ValueFromPipeline = $true)]$Rule) process { [pscustomobject]@{ Program = 'C:\game\eFootball.exe' } }
}
function global:Fake-NewNetFirewallRule($DisplayName, $Group, $Description, $Direction, $Action, $Protocol, $RemoteAddress, $Program, $Package) {
    $global:CmpCreated = 1 + [int]$global:CmpCreated
    if ($global:Cmp.FailAtRule -and $global:CmpCreated -eq $global:Cmp.FailAtRule) { Write-CmpLog 'FW-NEW fails'; throw 'fake firewall error' }
    Write-CmpLog "FW-NEW $DisplayName|$Group|$Direction|$Action|$Protocol|$Program|$Package|$Description|$(@($RemoteAddress) -join ',')"
    New-FakeRule $DisplayName $Group $Description
}
function global:Fake-RemoveNetFirewallRule {
    param([Parameter(ValueFromPipeline = $true)]$Rule, [string]$Name)
    process { $n = $Name; if ($Rule) { $n = "$($Rule.Name) (pipe)" }; Write-CmpLog "FW-REMOVE $n" }
}

# --- game and match
function global:Fake-FindGameExe { if ($global:Cmp.Game) { 'C:\game\eFootball.exe' } }
function global:Fake-FindGamePackages { if ($global:Cmp.Store) { [pscustomobject]@{ Name = 'KONAMI.eFootball_x'; Sid = 'S-1-15-2-1' } } }
function global:Fake-GetProcess([string]$Name, [int]$Id, $ErrorAction) {
    if ($Id -and $Id -ne 4242) { return Microsoft.PowerShell.Management\Get-Process -Id $Id }   # the window reads its own icon
    if (-not $global:Cmp.Running) { return }
    if ($Id -and $global:Cmp.DiesAfter) {
        $global:CmpAlive = 1 + [int]$global:CmpAlive
        if ($global:CmpAlive -gt $global:Cmp.DiesAfter) { return }
    }
    [pscustomobject]@{ Id = 4242; Name = 'eFootball' }
}
function global:Fake-GetGamePorts([int]$ProcessId) { Write-CmpLog "PORTS $ProcessId"; @($global:Cmp.Ports) }
function global:Fake-GetCommand($Name, $ErrorAction, $CommandType) {
    if ($Name -eq 'pktmon.exe') { if ($global:Cmp.NoPktmon) { return }; return 'pktmon' }
    Microsoft.PowerShell.Core\Get-Command @PSBoundParameters
}
function global:Fake-InvokePktmonCapture([int[]]$Ports, [int]$Seconds) {
    Write-CmpLog "CAPTURE $($Ports -join ',') $Seconds"
    if ($global:Cmp.CaptureFails) { throw 'fake capture error' }
    $peer = $global:Cmp.Peer
    1..[int]$global:Cmp.Packets | ForEach-Object { "12:00 ... 192.168.0.5.3074 > $peer.5736: UDP, length 90" }
    1..200 | ForEach-Object { '12:00 ... 192.168.0.5.3074 > 54.200.1.1.443: Flags [P.]' }
    '12:00 ... 192.168.0.5.3074 > 192.168.0.1.53: UDP'
}
function global:Fake-FindPingableAddress([string[]]$Cidrs) { Write-CmpLog "NEIGHBOUR $($Cidrs -join ',')"; $global:Cmp.Neighbour }

function global:Fake-NewObject {
    # Only Ping is faked: every Ping object answers with the scenario's sequence (-1 = lost).
    if ($args[0] -ne 'Net.NetworkInformation.Ping') { $o = Microsoft.PowerShell.Utility\New-Object @args; return , $o }
    $fake = [pscustomobject]@{ I = 0 }
    $fake | Add-Member ScriptMethod Send {
        param($Ip, $Timeout)
        $seq = @($global:Cmp.Pings); $v = $seq[$this.I % $seq.Count]; $this.I++
        if ($global:Cmp.Silent -contains $Ip -or $v -lt 0) { return [pscustomobject]@{ Status = 'TimedOut'; RoundtripTime = 0 } }
        [pscustomobject]@{ Status = 'Success'; RoundtripTime = $v }
    }
    $fake | Add-Member ScriptMethod Dispose { }
    , $fake
}

$fakes = @{
    'Test-Admin' = 'Fake-TestAdmin'; 'Get-Date' = 'Fake-GetDate'; 'Start-Sleep' = 'Fake-StartSleep'; 'Invoke-RestMethod' = 'Fake-InvokeRestMethod'
    'Measure-AllTargets' = 'Fake-MeasureAllTargets'; 'Write-Progress' = 'Fake-WriteProgress'; 'Out-Host' = 'Fake-OutHost'; 'Read-Host' = 'Fake-ReadHost'
    'Get-NetFirewallRule' = 'Fake-GetNetFirewallRule'; 'Get-NetFirewallAddressFilter' = 'Fake-GetNetFirewallAddressFilter'
    'Get-NetFirewallApplicationFilter' = 'Fake-GetNetFirewallApplicationFilter'; 'New-NetFirewallRule' = 'Fake-NewNetFirewallRule'
    'Remove-NetFirewallRule' = 'Fake-RemoveNetFirewallRule'; 'Find-GameExe' = 'Fake-FindGameExe'; 'Find-GamePackages' = 'Fake-FindGamePackages'
    'Get-Process' = 'Fake-GetProcess'; 'Get-GamePorts' = 'Fake-GetGamePorts'; 'Get-Command' = 'Fake-GetCommand'
    'Invoke-PktmonCapture' = 'Fake-InvokePktmonCapture'; 'Find-PingableAddress' = 'Fake-FindPingableAddress'; 'New-Object' = 'Fake-NewObject'
}
foreach ($k in $fakes.Keys) { Set-Alias -Name $k -Value $fakes[$k] -Scope Global -Force }
