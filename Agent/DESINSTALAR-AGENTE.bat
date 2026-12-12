@echo off
title NZ CYBER AUDIT - Remover agente
cd /d "%~dp0"
powershell.exe -NoProfile -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','\"%~dp0NZCA-Agent.ps1\"','-Mode','Uninstall')"
echo.
echo Agente removido (se o Windows pediu confirmacao, aceite).
pause
