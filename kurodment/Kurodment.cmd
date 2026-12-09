@echo off
rem Starts the launcher and closes this window at once (the launcher has a window of its own).
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0bin\Kurodment.ps1"
exit /b 0
