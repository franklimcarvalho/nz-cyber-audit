@echo off
title NZ CYBER AUDIT 5.3 PRO - Instalar agente
cd /d "%~dp0"
powershell.exe -NoProfile -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','\"%~dp0NZCA-Agent.ps1\"','-Mode','Install')"
echo.
echo Se o Windows pediu confirmacao de Administrador, aceite.
echo O agente coleta um snapshot rapido a cada 15 minutos e na inicializacao,
echo gravado em C:\ProgramData\NZCyberAudit\snapshot.json (somente administradores).
echo Nenhuma porta nova foi aberta.
pause
