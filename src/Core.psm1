# Core: what every other layer may use. Depends on nothing.
# Version, data folder, default settings, administrator check and IPv4 arithmetic.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

$AppInfo = [pscustomobject]@{
    Version = '2.0.2'
    Credit  = 'Powered by @mrstalex'
    DataDir = Join-Path $env:LOCALAPPDATA 'eFootball Region Lock'
}

# The console declares the same values in its param() block, where they must be literals.
# tests\Core.Tests.ps1 fails if the two ever differ.
$DefaultSettings = [pscustomobject]@{
    MaxPing        = 100
    MaxServers     = 4
    MinServers     = 2
    CaptureSeconds = 6
    ProcessName    = 'eFootball'
}

function Get-AppInfo { $AppInfo }

function Get-DefaultSettings { $DefaultSettings }

function Initialize-DataFolder {
    if (-not (Test-Path -LiteralPath $AppInfo.DataDir)) { New-Item -ItemType Directory -Path $AppInfo.DataDir -Force | Out-Null }
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function ConvertTo-IPv4Number([string]$Ip) {
    $addr = $null
    if (-not [Net.IPAddress]::TryParse($Ip, [ref]$addr)) { return $null }
    if ($addr.AddressFamily -ne 'InterNetwork') { return $null }
    $b = $addr.GetAddressBytes()
    [int64]$b[0] * 16777216 + [int64]$b[1] * 65536 + [int64]$b[2] * 256 + [int64]$b[3]
}

function Test-PublicIPv4([string]$Ip) {
    $n = ConvertTo-IPv4Number $Ip
    if ($null -eq $n) { return $false }
    $private = @(
        @('10.0.0.0', 8), @('172.16.0.0', 12), @('192.168.0.0', 16), @('100.64.0.0', 10),
        @('127.0.0.0', 8), @('169.254.0.0', 16), @('0.0.0.0', 8), @('224.0.0.0', 3)
    )
    foreach ($r in $private) {
        $mask = (4294967295 -shl (32 - $r[1])) -band 4294967295
        if (($n -band $mask) -eq ((ConvertTo-IPv4Number $r[0]) -band $mask)) { return $false }
    }
    $true
}

function Test-Cidr([string]$Cidr) {
    if ([string]::IsNullOrWhiteSpace($Cidr)) { return $false }
    $parts = $Cidr.Split('/')
    if ($parts.Count -ne 2) { return $false }
    $addr = $null
    if (-not [Net.IPAddress]::TryParse($parts[0], [ref]$addr)) { return $false }
    $len = 0
    if (-not [int]::TryParse($parts[1], [ref]$len)) { return $false }
    $max = 32
    if ($addr.AddressFamily -eq 'InterNetworkV6') { $max = 128 }
    ($len -ge 0 -and $len -le $max)
}

function Test-InCidr([string]$Ip, [string]$Cidr) {
    $n = ConvertTo-IPv4Number $Ip
    $parts = $Cidr.Split('/')
    $net = ConvertTo-IPv4Number $parts[0]
    if ($null -eq $n -or $null -eq $net) { return $false }
    $len = [int]$parts[1]
    $mask = 0; if ($len -gt 0) { $mask = (4294967295 -shl (32 - $len)) -band 4294967295 }
    (($n -band $mask) -eq ($net -band $mask))
}

Export-ModuleMember -Function Get-AppInfo, Get-DefaultSettings, Initialize-DataFolder, Test-Admin,
    ConvertTo-IPv4Number, Test-PublicIPv4, Test-Cidr, Test-InCidr
