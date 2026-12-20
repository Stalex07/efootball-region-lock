# Game: where eFootball is installed (Steam, Xbox app / Microsoft Store). Depends on nothing.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

function Find-GameExe {
    $found = New-Object System.Collections.Generic.List[string]
    $rel = 'steamapps\common\eFootball\eFootball\Binaries\Win64\eFootball.exe'

    # Steam: main install + every library folder
    $roots = @()
    foreach ($key in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam') {
        try {
            $v = Get-ItemProperty -Path $key -ErrorAction Stop
            foreach ($name in 'SteamPath', 'InstallPath') {
                if ($v.PSObject.Properties[$name] -and $v.$name) { $roots += ($v.$name -replace '/', '\') }
            }
        } catch { }
    }
    $libs = @()
    foreach ($r in ($roots | Sort-Object -Unique)) {
        $libs += $r
        $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            $text = Get-Content -LiteralPath $vdf -Raw
            foreach ($m in [regex]::Matches($text, '"path"\s+"([^"]+)"')) {
                $libs += ($m.Groups[1].Value -replace '\\\\', '\')
            }
        }
    }
    foreach ($lib in ($libs | Sort-Object -Unique)) {
        $p = Join-Path $lib $rel
        if (Test-Path -LiteralPath $p) { $found.Add((Get-Item -LiteralPath $p).FullName) }
    }

    # Xbox app / Microsoft Store: the default "XboxGames" folder on every local drive,
    # plus the package install folder when Windows lets us read it.
    $storeDirs = @()
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -ne 'Fixed' -or -not $drive.IsReady) { continue }
        $xg = Join-Path $drive.RootDirectory.FullName 'XboxGames'
        if (Test-Path -LiteralPath $xg) {
            $storeDirs += @(Get-ChildItem -LiteralPath $xg -Directory -Filter '*eFootball*' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        }
    }
    foreach ($pkg in @(Get-AppxPackage -Name '*eFootball*' -ErrorAction SilentlyContinue)) {
        if ($pkg.InstallLocation) { $storeDirs += $pkg.InstallLocation }
    }
    foreach ($dir in ($storeDirs | Sort-Object -Unique)) {
        $exe = Get-ChildItem -LiteralPath $dir -Recurse -Filter 'eFootball*.exe' -ErrorAction SilentlyContinue |
            Where-Object { $_.Length -gt 50MB } | Select-Object -First 1
        if ($exe) { $found.Add($exe.FullName) }
    }

    @($found | Sort-Object -Unique)
}

function Get-AppContainerSid([string]$FamilyName) {
    if (-not ('RegionLock.UserEnv' -as [type])) {
        Add-Type -Namespace RegionLock -Name UserEnv -MemberDefinition @'
[DllImport("userenv.dll", CharSet = CharSet.Unicode)]
public static extern int DeriveAppContainerSidFromAppContainerName(string name, out IntPtr sid);
[DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern bool ConvertSidToStringSid(IntPtr sid, out string sidString);
[DllImport("advapi32.dll")]
public static extern IntPtr FreeSid(IntPtr sid);
'@
    }
    $ptr = [IntPtr]::Zero
    if ([RegionLock.UserEnv]::DeriveAppContainerSidFromAppContainerName($FamilyName, [ref]$ptr) -ne 0) { return $null }
    try {
        $sidString = $null
        if ([RegionLock.UserEnv]::ConvertSidToStringSid($ptr, [ref]$sidString)) { $sidString } else { $null }
    } finally {
        [void][RegionLock.UserEnv]::FreeSid($ptr)
    }
}

function Find-GamePackages {
    # Microsoft Store packages get an extra rule bound to the package identity,
    # which matches the game even when its install folder cannot be read.
    $list = @()
    foreach ($pkg in @(Get-AppxPackage -Name '*eFootball*' -ErrorAction SilentlyContinue)) {
        $sid = Get-AppContainerSid $pkg.PackageFamilyName
        if ($sid) { $list += [pscustomobject]@{ Name = $pkg.PackageFamilyName; Sid = $sid } }
    }
    $list
}

function Get-GameTargets([string[]]$Paths) {
    # The eFootball executables / Store packages the rules will be bound to.
    # Missing = a -GamePath that does not exist (nothing else is returned then).
    $exes = @(); $packages = @()
    if ($Paths) {
        foreach ($p in $Paths) {
            if (Test-Path -LiteralPath $p) { $exes += (Get-Item -LiteralPath $p).FullName }
            else { return [pscustomobject]@{ Exes = @(); Packages = @(); Targets = @(); Missing = $p } }
        }
    } else {
        $exes = @(Find-GameExe)
        $packages = @(Find-GamePackages)
    }
    $targets = @()
    $targets += @($exes | ForEach-Object { @{ Program = $_ } })
    $targets += @($packages | ForEach-Object { @{ Package = $_.Sid } })
    [pscustomobject]@{ Exes = $exes; Packages = $packages; Targets = $targets; Missing = $null }
}

function Test-GameRunning { [bool](Get-Process -Name 'eFootball' -ErrorAction SilentlyContinue) }

Export-ModuleMember -Function Find-GameExe, Find-GamePackages, Get-GameTargets, Test-GameRunning
