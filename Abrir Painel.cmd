@echo off
cd /d "%~dp0"
git pull -q 2>nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0painel.ps1"
if errorlevel 1 pause
