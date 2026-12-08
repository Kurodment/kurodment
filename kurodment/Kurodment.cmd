@echo off
title Kurodment
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0bin\Kurodment.ps1"
if errorlevel 1 (
    echo.
    echo Kurodment exited with error %errorlevel%.
    pause
)
