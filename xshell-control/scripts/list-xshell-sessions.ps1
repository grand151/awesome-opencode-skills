# list-xshell-sessions.ps1 - 列出远程服务器 XShell 8 当前打开的会话标签及其服务
# usage:
#   powershell -ExecutionPolicy Bypass -File list-xshell-sessions.ps1

$ErrorActionPreference = "Continue"
$key = "$env:USERPROFILE\.ssh\<PRIVATE_KEY_NAME>"
$hostName = "<SERVER_USER>@<SERVER_HOST>"
$port = <SSH_PORT>

# 远程脚本（纯 ASCII，中文输出用 UTF8）
$remoteBody = @(
'[Console]::OutputEncoding = [System.Text.Encoding]::UTF8'
'$ErrorActionPreference = "Continue"'
'try { [System.Text.Encoding]::GetEncoding(936) | Out-Null } catch {}'
'if (-not [System.Text.Encoding]::GetEncoding(936)) { [System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance) }'
'$enc = [System.Text.Encoding]::GetEncoding(936)'
'$map = @{}'
'$base = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("SOFTWARE\NetSarang\Xshell\8\windows\0")'
'if ($base) {'
'  foreach ($sub in $base.GetSubKeyNames()) {'
'    $sk = $base.OpenSubKey($sub)'
'    $s = $sk.GetValue("session")'
'    if ($s) { $map[$sub] = $s }'
'    $sk.Close()'
'  }'
'  $base.Close()'
'}'
'$allProcs = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue'
'foreach ($pidStr in ($map.Keys | Sort-Object { [int]$_ })) {'
'  $sessPath = $map[$pidStr]'
'  if (-not (Test-Path $sessPath)) { continue }'
'  $content = [System.IO.File]::ReadAllText($sessPath, $enc)'
'  $protocol = ""'
'  if ($content -match "(?m)^Protocol=(.*)$") { $protocol = $Matches[1] }'
'  $expectCount = "0"'
'  if ($content -match "(?m)^ExpectSend_Count=(.*)$") { $expectCount = $Matches[1] }'
'  $sessName = (Split-Path $sessPath -Leaf) -replace "\.xsh$", ""'
'  Write-Output ("[SESSION] " + $sessName + " | PID=" + $pidStr + " | Protocol=" + $protocol)'
'  for ($i = 0; $i -lt [int]$expectCount; $i++) {'
'    $pat = "(?m)^ExpectSend_Send_" + $i + "=(.*)$"'
'    if ($content -match $pat) { Write-Output ("  CMD: " + $Matches[1]) }'
'  }'
'  $children = @($allProcs | Where-Object { $_.ParentProcessId -eq [int]$pidStr })'
'  if ($children.Count -eq 0) { Write-Output "  PROC: (none)" }'
'  foreach ($ch in $children) {'
'    $ports = ""'
'    $tcp = Get-NetTCPConnection -OwningProcess $ch.ProcessId -State Listen -ErrorAction SilentlyContinue'
'    if ($tcp) { $ports = ($tcp | ForEach-Object { $_.LocalPort } | Sort-Object -Unique) -join "," }'
'    Write-Output ("  PROC: PID=" + $ch.ProcessId + " " + $ch.Name + " | Listen=" + $ports)'
'  }'
'  Write-Output ""'
'}'
'Write-Output "===== ALL SERVICE PROCS ====="'
'foreach ($s in @($allProcs | Where-Object { $_.Name -match "node|java|python|cloudreve|ddns|frp|mediamtx" } | Sort-Object Name)) {'
'  $ports = ""'
'  $tcp = Get-NetTCPConnection -OwningProcess $s.ProcessId -State Listen -ErrorAction SilentlyContinue'
'  if ($tcp) { $ports = ($tcp | ForEach-Object { $_.LocalPort } | Sort-Object -Unique) -join "," }'
'  Write-Output ("PID=" + $s.ProcessId + " " + $s.Name + " | Listen=" + $ports)'
'}'
) -join "`r`n"
$localRemote = Join-Path $env:TEMP "xshell_list_remote.ps1"
[System.IO.File]::WriteAllText($localRemote, $remoteBody, [System.Text.Encoding]::UTF8)

scp -i $key -P $port -o StrictHostKeyChecking=no $localRemote ("{0}:E:/xshell_list_remote.ps1" -f $hostName) 2>$null
if ($LASTEXITCODE -ne 0) { throw "scp failed" }
ssh -i $key -p $port -o StrictHostKeyChecking=no $hostName "powershell -NoProfile -ExecutionPolicy Bypass -File E:\xshell_list_remote.ps1" 2>$null
ssh -i $key -p $port -o StrictHostKeyChecking=no $hostName "del /q E:\xshell_list_remote.ps1 2>nul" 2>$null
Remove-Item $localRemote -Force -ErrorAction SilentlyContinue
Write-Output "DONE"