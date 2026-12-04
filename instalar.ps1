$Cfg = Join-Path $env:APPDATA 'PainelSYM'; New-Item -ItemType Directory -Force $Cfg | Out-Null
Write-Host 'Login SQL padrao das bases SYM (fica criptografado so para o seu usuario do Windows):'
Get-Credential -Message 'Login SQL padrao SYM' | Export-Clixml (Join-Path $Cfg 'cred.xml')
Write-Host 'Login salvo.'
