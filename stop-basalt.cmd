@echo off
rem stop-basalt.cmd - double-clickable stopper (bypasses the PowerShell execution policy)
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0stop-basalt.ps1" %*
echo.
pause
