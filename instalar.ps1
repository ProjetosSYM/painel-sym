$Cfg = Join-Path $env:APPDATA 'PainelSYM'; New-Item -ItemType Directory -Force $Cfg | Out-Null
Write-Host 'Login SQL das bases SYM (fica criptografado so para o seu usuario do Windows)'
$u = Read-Host 'Usuario SQL'
$p = Read-Host 'Senha SQL' -AsSecureString
New-Object PSCredential($u, $p) | Export-Clixml (Join-Path $Cfg 'cred.xml')
Write-Host 'Login salvo.'