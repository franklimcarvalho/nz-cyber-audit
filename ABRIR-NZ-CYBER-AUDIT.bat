@echo off
title NZ CYBER AUDIT 5.3 PRO
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0NZ-CYBER-AUDIT.ps1"
if errorlevel 1 (
  echo.
  echo Nao foi possivel abrir o NZ CYBER AUDIT.
  echo Verifique se a pasta foi extraida por completo e tente de novo.
  pause
)
