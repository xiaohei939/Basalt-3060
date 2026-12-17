@echo off
rem start-basalt.cmd - double-clickable launcher (bypasses the PowerShell execution policy)
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-basalt.ps1" %*
echo.
pause
