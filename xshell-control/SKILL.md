---
name: xshell-control
description: 控制远程服务器（<SERVER_HOST>）上的 XShell 8 客户端：创建本地会话（Protocol=LOCAL）、列出运行中的会话与服务、打开会话、执行命令。Use when the user says "XShell"、"Xshell 会话"、"创建本地会话"、"开一个会话"、"xshell 打开"、"列出 xshell 会话"、"xshell 在跑什么"、或需要在服务器桌面用 XShell 新建标签/管理进程。
---

# XShell 8 远程控制（<SERVER_HOST>）

## 服务器信息
- 主机: `<SERVER_HOST>`，SSH 端口: `<SSH_PORT>`，用户: `<SERVER_USER>`，私钥: `C:\Users\<LOCAL_USERNAME>\.ssh\<PRIVATE_KEY_NAME>`
- XShell 8 安装位置（32 位）: `E:\Xshell8\Xshell.exe`（绿色版，<XSH_VERSION>，当前正在运行）
- 会话目录: `C:\Users\<SERVER_USER>\Documents\NetSarang Computer\8\Xshell\Sessions\`
- 已有会话组: `相关服务`（cloudreve/ddns-go/frps/mediamtx/导航站/工具站/考研/视频信息提取）、`Minecraft`（ATM10）
- 注意：**服务器上的 XShell 是单实例 GUI**，已运行实例在用户桌面。通过 SSH 直接 Start-Process 启动的 GUI 看不到；必须用 `schtasks /IT`（交互式任务）才能在用户桌面打开新标签。

## 支持的操作

### 1. 创建本地会话（核心）
```powershell
# 本地（本机）执行
powershell -ExecutionPolicy Bypass -File C:\Users\<LOCAL_USERNAME>\scripts\xshell-control\create-xshell-session.ps1 `
  -SessionName "my_svc" -Command "cd /d E:\web\<APP_DIR> && node index.js" [-NoOpen] [-GroupName 相关服务]
```
参数：`-SessionName` 会话名（中文也支持）、`-Command` 打开后自动执行的命令（中文也支持，内部 base64 传）、`-NoOpen` 只建不打开、`-GroupName` 放入指定会话组（中文组名支持）。

### 2. 列出运行中的会话与服务（含端口）
```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\<LOCAL_USERNAME>\scripts\xshell-control\list-xshell-sessions.ps1
```
原理：注册表 `HKCU\SOFTWARE\NetSarang\Xshell\8\windows\0\<PID>` 把每个 XshellCore 进程映射到 `.xsh` 会话文件 → 读 `ExpectSend_Send_0` 启动命令 → 端口反查进程。输出每个标签的会话名/PID/Protocol/启动命令，以及全部服务进程 PID + 监听端口。

### 3. 列出会话文件（不查进程）
```powershell
ssh -i "$env:USERPROFILE\.ssh\<PRIVATE_KEY_NAME>" -p <SSH_PORT> -o StrictHostKeyChecking=no <SERVER_USER>@<SERVER_HOST> "dir /b "C:\Users\<SERVER_USER>\Documents\NetSarang Computer\8\Xshell\Sessions\相关服务\*.xsh""
```

### 4. 向已开会话发命令
已打开的会话可用 XShell 内置脚本（Tools→Scripting，xsh.Session/Screen API），或直接改 `.xsh` 的 ExpectSend_Send_0 后重开。当前自动化优先走"改配置+重开"路径。

## 核心原理
XShell 8 会话 = 一个 INI 格式的 `.xsh` 文件。**本地会话**的关键配置：
- `[CONNECTION]` 节: `Protocol=LOCAL`（本地 shell，连本机 cmd），`Host=` 留空
- `[CONNECTION:AUTHENTICATION]` 节: `UseExpectSend=1` + `ExpectSend_Count=1` + `ExpectSend_Send_0=<打开后自动执行的命令>`（如 `cd "E:\web\<APP_DIR>" \n node index.js \n`）
- 文件编码: **GBK (代码页 936)**；模板可直接复制 `Minecraft\ATM10.xsh`

## 创建本地会话流程（脚本内部三步）
1. **生成 .xsh**：读取模板 `ATM10.xsh`（GBK）→ 替换 Protocol/Host/ExpectSend 等 → GBK 写入会话目录（文件名建议 ASCII，避免编码坑）
2. **scp 上传**：把远程执行脚本上传到 `E:\xshell_create_remote.ps1`（远程脚本里不写中文字面量，中文命令用 base64 传）
3. **schtasks 交互式打开**：创建临时 bat → `schtasks /create /it` → `/run` → 验证 XshellCore 进程数 +1 → 删除任务

## 列出会话流程（脚本内部）
1. `reg query HKCU\SOFTWARE\NetSarang\Xshell\8\windows\0 /s` 或 .NET Registry 读取 PID→会话映射
2. 对每个 `.xsh`（GBK 读取）解析 Protocol / ExpectSend_Send_0
3. `Get-CimInstance Win32_Process` + `Get-NetTCPConnection` 反查服务进程与监听端口
注意：服务进程挂在 `XshellCore → cmd → 服务` 链下，不能直接按子进程关联，要用注册表映射 + 端口反查交叉验证。

## 安全与清理规范（重要）
1. **远程测试脚本必须清理**：所有上传到远程服务器（`E:\` 或 `%TEMP%`）的临时 .ps1/.bat 文件，在任务完成后**必须**立即删除：`del /q E:\xshell_*.ps1 E:\xshell_*.bat 2>nul`，并复查 `dir /b E:\*.ps1` 确认无残留
2. **本地临时脚本必须清理**：本机 `C:\Users\<LOCAL_USERNAME>\` 根目录和 `%TEMP%` 下的探测脚本用完即删（`Remove-Item`）
3. **不要留探测文件**：涉及会话/注册表探测的脚本，跑完即删，不要堆积
4. **敏感信息保护**：本 skill 含服务器地址/私钥路径，**不要**推送到公开仓库；公开版本必须脱敏（用占位符替换主机名、私钥路径、用户名）
5. **token 安全**：GitHub token 不落盘、不写入 git config，推送用临时拼接 URL

## 关键坑（必须遵守）
1. **远程默认 shell 是 cmd**，复杂 PowerShell 一律写成 .ps1 上传执行，不要内联（引号嵌套必炸）
2. **脚本/文件名一律用 ASCII**，中文字面量经 scp + 编码转换会乱码（如 "测试" 变 "娴嬭瘯"）；中文命令用 base64 传入
3. **GBK 编码**：PowerShell 7 需 `[System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)` 才能用 936
4. **schtasks /IT 才能上桌面**，用完立即 `/delete`；不要用 Start-Process 直接起 GUI
5. 验证成功标志：`XshellCore` 进程数 +1（每个标签一个进程）
6. 不要全盘 `dir /s /b` 找文件，按已知路径操作
7. PowerShell 里 `$pid` 是只读保留变量，不要赋值（改用其他变量名）

## 脚本位置
- `C:\Users\<LOCAL_USERNAME>\scripts\xshell-control\create-xshell-session.ps1`（创建会话）
- `C:\Users\<LOCAL_USERNAME>\scripts\xshell-control\list-xshell-sessions.ps1`（列出会话+服务）
