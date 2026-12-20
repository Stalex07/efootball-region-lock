# Data: the official IP lists of Google and Amazon, and the names of their regions.
# Depends on Core and Localization.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

Import-Module (Join-Path $PSScriptRoot 'Core.psm1')
Import-Module (Join-Path $PSScriptRoot 'Localization.psm1')

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$GcpRangesUrl = 'https://www.gstatic.com/ipranges/cloud.json'
$AwsRangesUrl = 'https://ip-ranges.amazonaws.com/ip-ranges.json'

$GcpNames = @{
    'africa-south1' = 'Johannesburg'; 'asia-east1' = 'Taiwan'; 'asia-east2' = 'Hong Kong'; 'asia-northeast1' = 'Tokyo'
    'asia-northeast2' = 'Osaka'; 'asia-northeast3' = 'Seoul'; 'asia-south1' = 'Mumbai'; 'asia-south2' = 'Delhi'
    'asia-southeast1' = 'Singapore'; 'asia-southeast2' = 'Jakarta'; 'asia-southeast3' = 'Bangkok'
    'australia-southeast1' = 'Sydney'; 'australia-southeast2' = 'Melbourne'; 'europe-central2' = 'Warsaw'
    'europe-north1' = 'Finland'; 'europe-north2' = 'Stockholm'; 'europe-southwest1' = 'Madrid'; 'europe-west1' = 'Belgium'
    'europe-west2' = 'London'; 'europe-west3' = 'Frankfurt'; 'europe-west4' = 'Netherlands'; 'europe-west6' = 'Zurich'
    'europe-west8' = 'Milan'; 'europe-west9' = 'Paris'; 'europe-west10' = 'Berlin'; 'europe-west12' = 'Turin'
    'me-central1' = 'Doha'; 'me-central2' = 'Dammam'; 'me-west1' = 'Tel Aviv'; 'northamerica-northeast1' = 'Montreal'
    'northamerica-northeast2' = 'Toronto'; 'northamerica-south1' = 'Queretaro'; 'southamerica-east1' = 'Sao Paulo'
    'southamerica-west1' = 'Santiago'; 'us-central1' = 'Iowa'; 'us-east1' = 'South Carolina'; 'us-east4' = 'N. Virginia'
    'us-east5' = 'Columbus'; 'us-south1' = 'Dallas'; 'us-west1' = 'Oregon'; 'us-west2' = 'Los Angeles'
    'us-west3' = 'Salt Lake City'; 'us-west4' = 'Las Vegas'
}

$AwsNames = @{
    'us-east-1' = 'N. Virginia'; 'us-east-2' = 'Ohio'; 'us-west-1' = 'N. California'; 'us-west-2' = 'Oregon'
    'ca-central-1' = 'Montreal'; 'ca-west-1' = 'Calgary'; 'mx-central-1' = 'Queretaro'; 'sa-east-1' = 'Sao Paulo'
    'sa-west-1' = 'Santiago'
    'eu-west-1' = 'Ireland'; 'eu-west-2' = 'London'; 'eu-west-3' = 'Paris'; 'eu-central-1' = 'Frankfurt'
    'eu-central-2' = 'Zurich'; 'eu-north-1' = 'Stockholm'; 'eu-south-1' = 'Milan'; 'eu-south-2' = 'Spain'
    'il-central-1' = 'Tel Aviv'; 'me-central-1' = 'UAE'; 'me-south-1' = 'Bahrain'; 'af-south-1' = 'Cape Town'
    'ap-east-1' = 'Hong Kong'; 'ap-east-2' = 'Taipei'; 'ap-south-1' = 'Mumbai'; 'ap-south-2' = 'Hyderabad'
    'ap-southeast-1' = 'Singapore'; 'ap-southeast-2' = 'Sydney'; 'ap-southeast-3' = 'Jakarta'
    'ap-southeast-4' = 'Melbourne'; 'ap-southeast-5' = 'Malaysia'; 'ap-southeast-7' = 'Thailand'
    'ap-northeast-1' = 'Tokyo'; 'ap-northeast-2' = 'Seoul'; 'ap-northeast-3' = 'Osaka'
}

# City codes used in Amazon Local Zone names (e.g. us-east-1-lim-1 = Lima)
$AwsZoneCities = @{
    'lim' = 'Lima'; 'bue' = 'Buenos Aires'; 'scl' = 'Santiago'; 'bog' = 'Bogota'; 'qro' = 'Queretaro'
    'mia' = 'Miami'; 'atl' = 'Atlanta'; 'bos' = 'Boston'; 'chi' = 'Chicago'; 'dfw' = 'Dallas'; 'hou' = 'Houston'
    'iah' = 'Houston'; 'kc' = 'Kansas City'; 'den' = 'Denver'; 'msp' = 'Minneapolis'; 'nyc' = 'New York'
    'phl' = 'Philadelphia'; 'lax' = 'Los Angeles'; 'las' = 'Las Vegas'; 'phx' = 'Phoenix'; 'pdx' = 'Portland'
    'sea' = 'Seattle'; 'los' = 'Lagos'; 'ham' = 'Hamburg'; 'waw' = 'Warsaw'; 'ath' = 'Athens'; 'ist' = 'Istanbul'
    'mct' = 'Muscat'; 'ccu' = 'Kolkata'; 'del' = 'Delhi'; 'bkk' = 'Bangkok'; 'tpe' = 'Taipei'; 'mnl' = 'Manila'
    'per' = 'Perth'; 'akl' = 'Auckland'; 'hel' = 'Helsinki'; 'cph' = 'Copenhagen'; 'mad' = 'Madrid'
    'mci' = 'Kansas City'; 'clt' = 'Charlotte'; 'hnl' = 'Honolulu'; 'man' = 'Manchester'; 'ber' = 'Berlin'
    'dtm' = 'Dortmund'; 'muc' = 'Munich'; 'han' = 'Hanoi'; 'sin' = 'Singapore'; 'sfo' = 'San Francisco'
    'tpa' = 'Tampa'; 'dtw' = 'Detroit'; 'bna' = 'Nashville'; 'was' = 'Washington'
}

function Get-ZoneCity([string]$Zone) {
    # us-east-1-lim-1 / us-west-2-las-1b / us-east-1-wl1-clt-wlz-1 / ap-southeast-1-sggov-sin-1b
    if ($Zone -match '-(?:wl\d-)?([a-z]{2,3})-(?:wlz-)?\d+[a-z]?$' -and $AwsZoneCities.ContainsKey($Matches[1])) { return $AwsZoneCities[$Matches[1]] }
    ''
}

function Get-CloudLists {
    # Official IP lists from Google and Amazon. Returns $null on failure.
    try {
        $g = Invoke-RestMethod -Uri $GcpRangesUrl -TimeoutSec 60
        $a = Invoke-RestMethod -Uri $AwsRangesUrl -TimeoutSec 60
    } catch {
        Say "Download failed: $($_.Exception.Message)" "Fallo la descarga: $($_.Exception.Message)" 'Red'
        return $null
    }
    $gc = @($g.prefixes).Count; $ac = @($a.prefixes).Count
    if ($gc -lt 100 -or $ac -lt 500) {
        Say ("The downloaded lists look incomplete (Google: {0}, Amazon: {1})." -f $gc, $ac) `
            ("Las listas descargadas parecen incompletas (Google: {0}, Amazon: {1})." -f $gc, $ac) 'Red'
        return $null
    }
    [pscustomobject]@{ Gcp = $g; Aws = $a }
}

function Get-MeasureTargets($Lists) {
    # Every region and Local Zone to measure (only well-formed codes, no China / GovCloud).
    $regionPattern = '^[a-z0-9-]+$'
    $list = New-Object System.Collections.Generic.List[object]
    $gcpRegions = @($Lists.Gcp.prefixes | ForEach-Object { $_.scope } |
        Where-Object { $_ -and $_ -ne 'global' -and $_ -cmatch $regionPattern } | Sort-Object -Unique)
    foreach ($r in $gcpRegions) {
        $loc = ''; if ($GcpNames.ContainsKey($r)) { $loc = $GcpNames[$r] }
        $list.Add([pscustomobject]@{ Provider = 'Google'; Region = $r; Location = $loc; IsZone = $false; Cidrs = @() })
    }
    $awsRegions = @($Lists.Aws.prefixes |
        Where-Object { $_.service -eq 'EC2' -and $_.region -eq $_.network_border_group -and $_.region -cmatch $regionPattern -and $_.region -notlike 'cn-*' -and $_.region -notlike 'us-gov-*' } |
        ForEach-Object { $_.region } | Sort-Object -Unique)
    foreach ($r in $awsRegions) {
        $loc = ''; if ($AwsNames.ContainsKey($r)) { $loc = $AwsNames[$r] }
        $list.Add([pscustomobject]@{ Provider = 'Amazon'; Region = $r; Location = $loc; IsZone = $false; Cidrs = @() })
    }
    $awsZones = @($Lists.Aws.prefixes |
        Where-Object { $_.service -eq 'EC2' -and $_.region -ne $_.network_border_group -and $_.network_border_group -cmatch $regionPattern -and $_.region -notlike 'cn-*' -and $_.region -notlike 'us-gov-*' } |
        Group-Object network_border_group | Sort-Object Name)
    foreach ($z in $awsZones) {
        $city = Get-ZoneCity $z.Name
        $loc = 'Local Zone'; if ($city) { $loc = "$city (Local Zone)" }
        $cidrs = @($z.Group | ForEach-Object { $_.ip_prefix } | Where-Object { Test-Cidr $_ })
        $list.Add([pscustomobject]@{ Provider = 'Amazon'; Region = $z.Name; Location = $loc; IsZone = $true; Cidrs = $cidrs })
    }
    $list
}

function New-CloudTable($Lists) {
    # Flat list of IPv4 networks with their cloud, region and city, for fast lookups.
    $rows = New-Object System.Collections.Generic.List[object]
    function Add-Net($Cidr, $Cloud, $Region, $Location, $Kind) {
        if (-not (Test-Cidr $Cidr)) { return }
        $parts = $Cidr.Split('/')
        $net = ConvertTo-IPv4Number $parts[0]
        if ($null -eq $net) { return }
        $len = [int]$parts[1]
        $mask = 0
        if ($len -gt 0) { $mask = (4294967295 -shl (32 - $len)) -band 4294967295 }
        $rows.Add([pscustomobject]@{ Net = ($net -band $mask); Mask = $mask; Len = $len; Cloud = $Cloud; Region = $Region; Location = $Location; Kind = $Kind })
    }
    foreach ($p in $Lists.Gcp.prefixes) {
        if (-not $p.PSObject.Properties['ipv4Prefix']) { continue }
        $loc = ''
        if ($GcpNames.ContainsKey($p.scope)) { $loc = $GcpNames[$p.scope] }
        Add-Net $p.ipv4Prefix 'Google Cloud' $p.scope $loc 'region'
    }
    foreach ($p in $Lists.Aws.prefixes) {
        if ($p.service -ne 'EC2' -and $p.service -ne 'GLOBALACCELERATOR') { continue }
        $region = $p.network_border_group
        $loc = ''
        $kind = 'region'
        if ($p.service -eq 'GLOBALACCELERATOR') {
            $kind = 'edge'
        } elseif ($p.network_border_group -ne $p.region) {
            $kind = 'zone'
            $loc = Get-ZoneCity $p.network_border_group
        } elseif ($AwsNames.ContainsKey($p.region)) {
            $loc = $AwsNames[$p.region]
        }
        Add-Net $p.ip_prefix 'Amazon AWS' $region $loc $kind
    }
    $rows
}

function Find-Cloud([string]$Ip, $Table) {
    # Most specific match wins.
    $n = ConvertTo-IPv4Number $Ip
    if ($null -eq $n) { return $null }
    $best = $null
    foreach ($r in $Table) {
        if (($n -band $r.Mask) -eq $r.Net) {
            if ($null -eq $best -or $r.Len -gt $best.Len) { $best = $r }
        }
    }
    $best
}

Export-ModuleMember -Function Get-CloudLists, Get-ZoneCity, Get-MeasureTargets, New-CloudTable, Find-Cloud
