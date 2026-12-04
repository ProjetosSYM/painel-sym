$Cfg = Join-Path $env:APPDATA 'PainelSYM'; New-Item -ItemType Directory -Force $Cfg | Out-Null
Write-Host 'Login SQL padrao das bases SYM (fica criptografado so para o seu usuario do Windows):'
Get-Credential -Message 'Login SQL padrao SYM' | Export-Clixml (Join-Path $Cfg 'cred.xml')
foreach ($b in 'videglass','tempermat','tempermed') {
  if ((Read-Host "A base $b usa login diferente? (s/N)") -eq 's') { Get-Credential -Message "Login SQL $b" | Export-Clixml (Join-Path $Cfg "cred_$b.xml") }
}
$w = New-Object -ComObject WScript.Shell
$s = $w.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Painel SYM.lnk'))
$s.TargetPath = Join-Path $PSScriptRoot 'Abrir Painel.cmd'; $s.WorkingDirectory = $PSScriptRoot; $s.Save()
Write-Host 'Pronto. Atalho "Painel SYM" criado na area de trabalho.'
