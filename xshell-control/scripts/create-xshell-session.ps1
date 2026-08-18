# create-xshell-session.ps1 - create a LOCAL session on remote XShell 8 and optionally open it on desktop
# usage:
#   powershell -ExecutionPolicy Bypass -File create-xshell-session.ps1 -SessionName "测试服务" -GroupName "相关服务" -Command "echo hi" [-NoOpen]
param(
  [Parameter(Mandatory=$true)][string]$SessionName,
  [string]$Command = "echo hello",
  [switch]$NoOpen,
  [string]$GroupName = ""
)

$ErrorActionPreference = "Continue"
$key = "$env:USERPROFILE\.ssh\<PRIVATE_KEY_NAME>"
$hostName = "<SERVER_USER>@<SERVER_HOST>"
$port = <SSH_PORT>

# base64 encode Chinese args (avoid GBK mangling through scp)
$sessB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($SessionName))
$grpB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($GroupName))
$cmdB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($Command))

$remoteBody = @(
'[Console]::OutputEncoding = [System.Text.Encoding]::UTF8'
'$ErrorActionPreference = "Continue"'
'try { [System.Text.Encoding]::GetEncoding(936) | Out-Null } catch {}'
'if (-not [System.Text.Encoding]::GetEncoding(936)) { [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance) }'
'$enc = [System.Text.Encoding]::GetEncoding(936)'
'# decode args'
'$sessName = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("__SESSB64__"))'
'$grpName = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("__GRPB64__"))'
'$cmd = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("__CMDB64__"))'
'$cmdEsc = $cmd.Replace("\", "\\").Replace("`"", "\`"")'
'$sessRoot = "C:\Users\<SERVER_USER>\Documents\NetSarang Computer\8\Xshell\Sessions"'
'$tpl = Join-Path $sessRoot "Minecraft\ATM10.xsh"'
'$content = [System.IO.File]::ReadAllText($tpl, $enc)'
'$content = $content -replace "(?m)^Protocol=.*$", "Protocol=LOCAL"'
'$content = $content -replace "(?m)^Host=.*$", "Host="'
'$content = $content -replace "(?m)^ExpectSend_Count=.*$", "ExpectSend_Count=1"'
'$content = $content -replace "(?m)^ExpectSend_Send_0=.*$", ("ExpectSend_Send_0=" + $cmdEsc)'
'$content = $content -replace "(?m)^UseExpectSend=.*$", "UseExpectSend=1"'
'$content = $content -replace "(?m)^CustomIcon=.*$", "CustomIcon="'
'$content = $content -replace "(?m)^Description=.*$", "Description=AI created local session"'
'$content = $content -replace "(?m)^UserName=.*$", "UserName="'
'$content = $content -replace "(?m)^Password=.*$", "Password="'
'# target dir (group)'
'$dir = $sessRoot'
'if ($grpName -ne "") {'
'  $dir = Join-Path $sessRoot $grpName'
'  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }'
'}'
'$out = Join-Path $dir ($sessName + ".xsh")'
'[System.IO.File]::WriteAllText($out, $content, $enc)'
'Write-Output ("CREATED: " + $out)'
'Write-Output ("OPEN_CMD: " + $cmd)'
'$lines = [System.IO.File]::ReadAllLines($out, $enc)'
'$lines | Where-Object { $_ -match "^(Protocol|Host|ExpectSend_Send_0|UseExpectSend|ExpectSend_Count)=" } | ForEach-Object { Write-Output ("  " + $_) }'
'# build open bat with GBK encoding so Chinese path survives cmd'
'$batPath = "E:\xshell_open.bat"'
'$batContent = "@echo off`r`n" + [char]34 + "E:\Xshell8\Xshell.exe" + [char]34 + " " + [char]34 + $out + [char]34'
'[System.IO.File]::WriteAllText($batPath, $batContent, $enc)'
'Write-Output ("BAT: " + $batPath)'
) -join "`r`n"
$remoteBody = $remoteBody.Replace("__SESSB64__", $sessB64).Replace("__GRPB64__", $grpB64).Replace("__CMDB64__", $cmdB64)
$localRemote = Join-Path $env:TEMP "xshell_create_remote.ps1"
[System.IO.File]::WriteAllText($localRemote, $remoteBody, [System.Text.Encoding]::UTF8)

# upload and run
scp -i $key -P $port -o StrictHostKeyChecking=no $localRemote ("{0}:E:/xshell_create_remote.ps1" -f $hostName) 2>$null
if ($LASTEXITCODE -ne 0) { throw "scp failed (exit $LASTEXITCODE)" }
ssh -i $key -p $port -o StrictHostKeyChecking=no $hostName "powershell -NoProfile -ExecutionPolicy Bypass -File E:\xshell_create_remote.ps1" 2>$null
if ($LASTEXITCODE -ne 0) { throw "remote create failed (exit $LASTEXITCODE)" }

# open on desktop via schtasks /IT
if (-not $NoOpen) {
  $openCmd = "schtasks /delete /tn AI_Xshell_Open /f 2>nul & schtasks /create /tn AI_Xshell_Open /tr E:\xshell_open.bat /sc once /st 23:59 /it /ru <SERVER_USER> & schtasks /run /tn AI_Xshell_Open & timeout /t 6 /nobreak >nul & schtasks /delete /tn AI_Xshell_Open /f 2>nul"
  ssh -i $key -p $port -o StrictHostKeyChecking=no $hostName $openCmd 2>$null
}

# cleanup
ssh -i $key -p $port -o StrictHostKeyChecking=no $hostName "del /q E:\xshell_create_remote.ps1 E:\xshell_open.bat 2>nul" 2>$null
Remove-Item $localRemote -Force -ErrorAction SilentlyContinue
Write-Output "DONE"