#Requires -Version 5.1
<#
.SYNOPSIS
    eFootball Region Lock - window (graphical interface). Powered by @mrstalex.

.DESCRIPTION
    This file only opens the window; the window itself is in src\UI\Window.psm1. It uses
    exactly the same layers as the console (measurement, selection, firewall rules, match
    tools), so the window and the console always behave the same way.

    Run.bat opens this window with administrator rights. Run-Console.bat opens the classic menu.
#>
[CmdletBinding()]
param(
    [ValidateSet('auto', 'en', 'es')]
    [string]$Lang = 'auto',

    # Build the window without showing it (used for automated checks).
    [switch]$NoShow
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.Application]::EnableVisualStyles()

# The window is started without a console, so any unexpected error is shown in a message box.
trap {
    [void][Windows.Forms.MessageBox]::Show("Unexpected error / Error inesperado:`n`n$($_.Exception.Message)", 'eFootball Region Lock', 'OK', 'Error')
    break
}

$WindowModule = Join-Path $PSScriptRoot 'src\UI\Window.psm1'
if (-not (Test-Path -LiteralPath $WindowModule)) {
    [void][Windows.Forms.MessageBox]::Show("The src folder was not found next to this file. Extract the whole ZIP and try again.`n`nNo se encontro la carpeta src junto a este archivo. Descomprime todo el ZIP y vuelve a intentarlo.", 'eFootball Region Lock', 'OK', 'Error')
    exit 1
}
Import-Module $WindowModule -Scope Local
Initialize-Window $Lang
if (-not $NoShow) { Show-Window }
