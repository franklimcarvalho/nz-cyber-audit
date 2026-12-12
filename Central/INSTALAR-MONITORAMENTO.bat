@echo off
title NZ CYBER AUDIT 5.3 PRO - Monitoramento automatico
cd /d "%~dp0"
powershell.exe -NoProfile -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','\"%~dp0Install-MonitorTask.ps1\"')"
echo.
echo Se o Windows pediu confirmacao de Administrador, aceite.
echo O monitoramento roda a cada 15 minutos enquanto voce estiver logado.
pause
