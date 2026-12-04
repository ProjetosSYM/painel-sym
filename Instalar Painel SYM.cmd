@echo off
title Instalar Painel SYM
set "DEST=%USERPROFILE%\PainelSYM"
echo === Painel SYM ===
where git >nul 2>&1 || (echo Instalando Git... & winget install -e --id Git.Git --silent --accept-package-agreements --accept-source-agreements & set "PATH=%PATH%;C:\Program Files\Git\cmd")
where claude >nul 2>&1 || (echo Instalando Claude Code... & powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://claude.ai/install.ps1 | iex" & set "PATH=%PATH%;%USERPROFILE%\.local\bin")
if exist "%DEST%\.git" (git -C "%DEST%" pull -q) else (echo Entre com sua conta GitHub se pedir... & git clone -q https://github.com/ProjetosSYM/painel-sym "%DEST%")
if not exist "%DEST%\painel.ps1" (echo Falhou o download. Peca acesso ao repositorio. & pause & exit /b 1)
if not exist "%APPDATA%\PainelSYM\cred.xml" powershell -NoProfile -ExecutionPolicy Bypass -File "%DEST%\instalar.ps1"
powershell -NoProfile -Command "$s=(New-Object -ComObject WScript.Shell).CreateShortcut([Environment]::GetFolderPath('Desktop')+'\Painel SYM.lnk');$s.TargetPath='%DEST%\Abrir Painel.cmd';$s.WorkingDirectory='%DEST%';$s.Save()"
echo.
echo Pronto! Na primeira vez que o Claude abrir, faca login com sua conta.
start "" "%DEST%\Abrir Painel.cmd"
