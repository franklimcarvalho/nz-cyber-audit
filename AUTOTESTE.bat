@echo off
title NZ CYBER AUDIT 5.3 PRO - Autoteste
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Testar-Sistema.ps1"
echo.
pause
