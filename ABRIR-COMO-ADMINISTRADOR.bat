@echo off
title NZ CYBER AUDIT 5.3 PRO - Administrador
cd /d "%~dp0"
powershell.exe -NoProfile -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File','\"%~dp0NZ-CYBER-AUDIT.ps1\"')"
