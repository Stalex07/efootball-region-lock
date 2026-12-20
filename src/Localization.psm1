# Localization: every text is written in English and Spanish. Depends on nothing.

$ErrorActionPreference = 'Stop'   # a module does not inherit it from the script that imports it

$UseEs = $false

function Set-Language([string]$Lang) {
    # auto = Spanish when Windows uses Spanish for its texts or its formats.
    if ($Lang -eq 'auto') {
        $script:UseEs = ((Get-UICulture).TwoLetterISOLanguageName -eq 'es') -or ((Get-Culture).TwoLetterISOLanguageName -eq 'es')
    } else {
        $script:UseEs = ($Lang -eq 'es')
    }
}

function T([string]$En, [string]$Es) { if ($script:UseEs) { $Es } else { $En } }

function Say([string]$En, [string]$Es, [string]$Color = 'Gray') {
    Write-Host (T $En $Es) -ForegroundColor $Color
}

Set-Language 'auto'

Export-ModuleMember -Function Set-Language, T, Say
