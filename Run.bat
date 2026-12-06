@echo off
setlocal
rem eFootball Region Lock - opens the window. For the classic text menu use Run-Console.bat.
set "SELF=%~f0"

net session >nul 2>&1
if %errorlevel% equ 0 goto admin
echo Requesting administrator rights... / Pidiendo permisos de administrador...
powershell -NoProfile -Command "Start-Process -FilePath $env:SELF -Verb RunAs"
exit /b

:admin
cd /d "%~dp0"
if not exist "%~dp0eFootball-RegionLock-GUI.ps1" (
    echo eFootball-RegionLock-GUI.ps1 not found. Extract the whole ZIP and try again.
    echo No se encontro eFootball-RegionLock-GUI.ps1. Descomprime todo el ZIP y vuelve a intentarlo.
    pause
    exit /b 1
)
start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "%~dp0eFootball-RegionLock-GUI.ps1"
exit /b
