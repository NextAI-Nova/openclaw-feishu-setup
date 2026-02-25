<#
.SYNOPSIS
OpenClaw + 飞书 一键安装脚本 (Windows)

.DESCRIPTION
此脚本用于在 Windows 环境下自动安装配置 OpenClaw 和飞书机器人接入。

.PARAMETER DryRun
走完所有交互流程，但不真正安装/写文件/启动服务

.PARAMETER Uninstall
卸载清理 OpenClaw 相关配置和数据
#>
[CmdletBinding()]
param (
    [switch]$DryRun,
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"

# ---- 辅助函数 ----
function Write-Color {
    param(
        [Parameter(Mandatory=$true, Position=0)]
        [string]$Text,
        [Parameter(Position=1)]
        [ConsoleColor]$Color = "White",
        [switch]$NoNewline
    )
    if ($NoNewline) {
        Write-Host $Text -ForegroundColor $Color -NoNewline
    } else {
        Write-Host $Text -ForegroundColor $Color
    }
}

function Write-Step {
    param([string]$Text)
    Write-Color "`n=== $Text ===" -Color Cyan
}

function Write-Success {
    param([string]$Text)
    Write-Color "[√] $Text" -Color Green
}

function Write-ErrorMsg {
    param([string]$Text)
    Write-Color "[x] $Text" -Color Red
}

function Write-WarningMsg {
    param([string]$Text)
    Write-Color "[!] $Text" -Color Yellow
}

function Write-Info {
    param([string]$Text)
    Write-Color "[-] $Text" -Color Blue
}

function Read-Input {
    param(
        [string]$Prompt,
        [string]$Default = "",
        [switch]$AllowBack
    )
    $promptText = if ($Default) { "${Prompt} [${Default}]: " } else { "${Prompt}: " }
    while ($true) {
        Write-Host $promptText -ForegroundColor Cyan -NoNewline
        $input = Read-Host
        
        if ([string]::IsNullOrWhiteSpace($input)) {
            if ($Default) { return $Default }
            Write-WarningMsg "输入不能为空，请重新输入。"
            continue
        }
        
        if ($AllowBack -and $input.Trim() -eq "b") {
            return "BACK_SIGNAL"
        }
        
        return $input.Trim()
    }
}

function Read-Secure {
    param(
        [string]$Prompt,
        [switch]$AllowBack
    )
    while ($true) {
        Write-Host "${Prompt}: " -ForegroundColor Cyan -NoNewline
        $secureString = Read-Host -AsSecureString
        $input = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto([System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureString))
        
        if ([string]::IsNullOrWhiteSpace($input)) {
            Write-WarningMsg "输入不能为空，请重新输入。"
            continue
        }
        
        if ($AllowBack -and $input.Trim() -eq "b") {
            return "BACK_SIGNAL"
        }
        
        return $input.Trim()
    }
}

function Read-Choice {
    param(
        [string]$Prompt,
        [array]$Options,
        [string]$Default = "",
        [switch]$AllowBack
    )
    $optionsStr = $Options -join "/"
    $promptText = if ($Default) { "$Prompt ($optionsStr) [$Default]: " } else { "$Prompt ($optionsStr): " }
    
    while ($true) {
        Write-Host $promptText -ForegroundColor Cyan -NoNewline
        $input = Read-Host
        
        if ([string]::IsNullOrWhiteSpace($input) -and $Default) {
            $input = $Default
        }
        
        $input = $input.Trim()
        
        if ($AllowBack -and $input -eq "b") {
            return "BACK_SIGNAL"
        }
        
        foreach ($opt in $Options) {
            if ($input -eq $opt) { return $input }
        }
        
        Write-WarningMsg "无效选择，请输入: $optionsStr"
    }
}

function Check-Command {
    param([string]$Command)
    return (Get-Command $Command -ErrorAction SilentlyContinue) -ne $null
}

function Copy-ToClipboard {
    param([string]$Text)
    if (Check-Command Set-Clipboard) {
        $Text | Set-Clipboard
        return $true
    } elseif (Check-Command clip.exe) {
        $Text | clip.exe
        return $true
    }
    return $false
}

function Open-Browser {
    param([string]$Url)
    Write-Info "正在打开浏览器: $Url"
    if (-not $DryRun) {
        Start-Process $Url
    }
}

function Get-RandomHex {
    param([int]$Length = 24)
    $bytes = New-Object Byte[] $Length
    $rng = [System.Security.Cryptography.RNGCryptoServiceProvider]::Create()
    $rng.GetBytes($bytes)
    return ($bytes | ForEach-Object { $_.ToString("x2") }) -join ""
}

function Test-Port {
    param([int]$Port)
    $tcp = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $Port)
    try {
        $tcp.Start()
        $tcp.Stop()
        return $true
    } catch {
        return $false
    }
}

function Get-FreePort {
    param([int]$StartPort = 18789)
    $port = $StartPort
    if (Test-Port $port) { return $port }
    
    # 找随机可用端口
    for ($i = 0; $i -lt 10; $i++) {
        $randomPort = Get-Random -Minimum 18000 -Maximum 19999
        if (Test-Port $randomPort) { return $randomPort }
    }
    return $StartPort # Fallback
}

# ---- 卸载流程 ----
if ($Uninstall) {
    Write-Step "开始卸载 OpenClaw 飞书配置"
    
    if (-not $DryRun) {
        if (Check-Command openclaw) {
            Write-Info "停止并卸载 Gateway 服务..."
            openclaw gateway stop --json 2>$null | Out-Null
            openclaw gateway uninstall --json 2>$null | Out-Null
        }
        
        $configPath = Join-Path $env:USERPROFILE ".openclaw\openclaw.json"
        if (Test-Path $configPath) {
            $bakPath = "$configPath.uninstall.bak"
            Move-Item $configPath $bakPath -Force
            Write-Success "配置文件已备份为: $bakPath"
        } else {
            Write-Info "未找到配置文件，无需清理。"
        }
        
        $Choice = Read-Choice "是否全局卸载 openclaw CLI 工具？" @("y", "n") "n"
        if ($Choice -eq "y") {
            Write-Info "正在卸载 openclaw..."
            npm uninstall -g openclaw
            Write-Success "卸载完成。"
        }
    } else {
        Write-Info "[DryRun] 模拟卸载服务、清理文件和 npm uninstall。"
    }
    
    Write-Success "卸载流程结束。"
    exit 0
}

# ---- 主安装流程状态机 ----

$state = @{
    apiKey = ""
    groupType = ""
    modelId = ""
    appId = ""
    appSecret = ""
    botName = "AI助手"
    port = 18789
}

function Step-EnvCheck {
    Write-Step "环境检测与安装"
    
    # 网络检测
    Write-Info "测试网络连接..."
    if (Test-Connection -ComputerName "www.nextai-code.com" -Count 1 -Quiet -ErrorAction SilentlyContinue) {
        Write-Success "NextAI 网络连接正常"
    } else {
        Write-WarningMsg "NextAI 网络连接异常，请确保网络通畅"
    }
    
    if ($DryRun) {
        Write-Info "[DryRun] 跳过实际的 Node.js 和 OpenClaw 安装"
        return 1
    }
    
    # Node.js 检测
    $needNode = $false
    if (Check-Command node) {
        $nodeVer = node -v
        Write-Info "检测到 Node.js: $nodeVer"
        $major = [int]($nodeVer -replace "^v", "" -replace "\..*", "")
        if ($major -lt 22) {
            Write-WarningMsg "Node.js 版本 ($major) 低于 22"
            $needNode = $true
        } else {
            Write-Success "Node.js 版本符合要求"
        }
    } else {
        Write-WarningMsg "未检测到 Node.js"
        $needNode = $true
    }
    
    if ($needNode) {
        Write-Info "准备安装 Node.js LTS..."
        if (Check-Command winget) {
            Write-Info "使用 winget 安装..."
            winget install OpenJS.NodeJS.LTS --silent --accept-package-agreements --accept-source-agreements
        } else {
            Write-Info "未找到 winget，尝试下载 MSI..."
            $msiUrl = "https://nodejs.org/dist/v22.14.0/node-v22.14.0-x64.msi"
            $msiPath = Join-Path $env:TEMP "node_install.msi"
            Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath
            Write-Info "运行安装程序..."
            Start-Process msiexec.exe -Wait -ArgumentList "/i $msiPath /quiet /norestart"
        }
        
        # 刷新环境变量
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
        
        if (Check-Command node) {
            Write-Success "Node.js 安装成功: $(node -v)"
        } else {
            Write-ErrorMsg "Node.js 安装失败或未生效，请重启终端后重试。"
            exit 1
        }
    }
    
    # OpenClaw 检测
    if (Check-Command openclaw) {
        $ocVer = openclaw --version
        Write-Info "检测到已安装 OpenClaw: $ocVer"
        $upgrade = Read-Choice "是否更新 OpenClaw 到最新版本？" @("y", "n") "n"
        if ($upgrade -eq "y") {
            Write-Info "正在更新 OpenClaw..."
            npm install -g openclaw@latest
        }
    } else {
        Write-Info "正在安装 OpenClaw CLI..."
        npm install -g openclaw@latest
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    }
    
    if (-not (Check-Command openclaw)) {
        Write-ErrorMsg "OpenClaw 安装失败，请检查 npm 配置。"
        exit 1
    }
    
    Write-Success "环境准备完毕"
    return 1
}

function Step-1-RegisterNextAI {
    Write-Step "第 1 步：注册 NextAI 获取 API Key"
    Write-Info "准备注册/获取 NextAI API Key..."
    
    $open = Read-Choice "是否现在打开浏览器前往 https://www.nextai-code.com 注册？" @("y", "n") "y" -AllowBack
    if ($open -eq "BACK_SIGNAL") { return 0 } # 回退无效，这里是第一步
    if ($open -eq "y") {
        Open-Browser "https://www.nextai-code.com"
    }
    
    Write-Color @"

NextAI 提供 Claude / GPT / Gemini 等模型的统一 API
充值汇率 1 人民币 = 1 美元额度，比官方直接省 86%

注册后创建 API Key 时，需要选择「分组」：

  ┌────────────────────────────────────────────────────┐
  │  💰 分组不同，倍率不同，费用差距很大！              │
  │                                                     │
  │  ● 默认分组：1 倍率，支持所有模型（比官方省 86%）   │
  │  ● Claude 特价：0.35 倍率，仅限 Claude（省 95%）⭐  │
  │  ● GPT 特价：0.5 倍率，仅限 GPT（省 93%）          │
  │  ● Gemini 特价：1 倍率，仅限 Gemini（省 86%）      │
  │                                                     │
  │  💡 只用 Claude？选 Claude 特价，10 块钱用很久      │
  │     需要多种模型？选默认分组更灵活                  │
  └────────────────────────────────────────────────────┘
"@ -Color Yellow
    
    while ($true) {
        $key = Read-Input "请输入您的 API Key (以 sk- 开头，输入 b 返回上一步)" $state.apiKey -AllowBack
        if ($key -eq "BACK_SIGNAL") { return 0 }
        
        if ($key -match "^sk-.*") {
            $state.apiKey = $key
            Write-Success "API Key 格式验证通过"
            break
        } else {
            Write-WarningMsg "API Key 格式不正确，应该以 sk- 开头"
        }
    }
    
    Write-Color "`n请选择您刚才在 NextAI 创建 API Key 时选择的【分组】：`n"
    Write-Host "1) 默认分组 (全模型)"
    Write-Host "2) Claude 特价"
    Write-Host "3) GPT 特价"
    Write-Host "4) Gemini 特价"
    Write-Host "b) 返回上一步修改 API Key"
    
    $grp = Read-Choice "请选择 [1-4]" @("1", "2", "3", "4", "b") -AllowBack
    if ($grp -eq "BACK_SIGNAL" -or $grp -eq "b") { return 1 }
    
    # 映射组类型
    if ($grp -eq "1") { $state.groupType = "default" }
    elseif ($grp -eq "2") { $state.groupType = "claude" }
    elseif ($grp -eq "3") { $state.groupType = "gpt" }
    elseif ($grp -eq "4") { $state.groupType = "gemini" }
    
    return 2
}

function Step-2-ChooseModel {
    Write-Step "第 2 步：选择 AI 模型"
    
    $models = @()
    if ($state.groupType -eq "default" -or $state.groupType -eq "claude" -or $state.groupType -eq "unknown") {
        $models += @{ id="nextai-claude/claude-sonnet-4-6"; name="Claude Sonnet 4.6 (推荐)" }
        $models += @{ id="nextai-claude/claude-opus-4-6"; name="Claude Opus 4.6" }
    }
    if ($state.groupType -eq "default" -or $state.groupType -eq "gpt" -or $state.groupType -eq "unknown") {
        $models += @{ id="nextai-openai/gpt-5.2"; name="GPT-5.2" }
    }
    if ($state.groupType -eq "default" -or $state.groupType -eq "gemini" -or $state.groupType -eq "unknown") {
        $models += @{ id="nextai-gemini/gemini-3.1-pro-high"; name="Gemini 3.1 Pro" }
    }
    
    if ($models.Count -eq 0) {
        $models += @{ id="nextai-claude/claude-sonnet-4-6"; name="Claude Sonnet 4.6" }
    }
    
    Write-Color "根据您的分组，推荐以下模型：`n"
    $options = @()
    for ($i=0; $i -lt $models.Count; $i++) {
        $idx = $i + 1
        Write-Host "$idx) $($models[$i].name)"
        $options += "$idx"
    }
    Write-Host "b) 返回上一步"
    
    $options += "b"
    
    $sel = Read-Choice "请选择模型" $options -AllowBack
    if ($sel -eq "BACK_SIGNAL" -or $sel -eq "b") { return 1 }
    
    $idx = [int]$sel - 1
    $state.modelId = $models[$idx].id
    Write-Success "已选择主模型: $($models[$idx].name)"
    return 3
}

function Step-3-CreateFeishuApp {
    Write-Step "第 3 步：创建飞书应用"
    
    Write-Color "即将自动打开飞书开发者后台："
    Write-Color "1. 飞书扫码登录"
    Write-Color "2. 点击「创建企业自建应用」"
    Write-Color "3. 填写名称，点击创建"
    
    $open = Read-Choice "是否现在打开浏览器前往 https://open.feishu.cn/app ？" @("y", "n", "b") "y" -AllowBack
    if ($open -eq "BACK_SIGNAL" -or $open -eq "b") { return 2 }
    
    if ($open -eq "y") {
        Open-Browser "https://open.feishu.cn/app"
    }
    
    $cont = Read-Input "应用创建完成后，按 Enter 继续 (输入 b 返回)" "" -AllowBack
    if ($cont -eq "BACK_SIGNAL") { return 2 }
    
    return 4
}

function Step-4-GetAppCredentials {
    Write-Step "第 4 步：获取应用凭证"
    Write-Color "请在飞书后台左侧菜单点击「凭证与基础信息」"
    
    while ($true) {
        $appId = Read-Input "请输入 App ID (以 cli_ 开头，输入 b 返回)" $state.appId -AllowBack
        if ($appId -eq "BACK_SIGNAL") { return 3 }
        
        if ($appId -match "^cli_.*") {
            $state.appId = $appId
            break
        } else {
            Write-WarningMsg "App ID 必须以 cli_ 开头"
        }
    }
    
    while ($true) {
        $appSecret = Read-Secure "请输入 App Secret (输入隐藏，输入 b 返回)" -AllowBack
        if ($appSecret -eq "BACK_SIGNAL") { return 3 }
        
        if ($appSecret.Length -ge 10) {
            $state.appSecret = $appSecret
            break
        } else {
            Write-WarningMsg "App Secret 似乎太短，请确认复制完整"
        }
    }
    
    $botName = Read-Input "请输入机器人名称" "AI助手" -AllowBack
    if ($botName -eq "BACK_SIGNAL") { return 3 }
    $state.botName = $botName
    
    return 5
}

function Step-5-ConfigurePermissions {
    Write-Step "第 5 步：配置应用权限"
    
    $permJsonPath = Join-Path $PSScriptRoot "feishu-permissions.json"
    $permJson = ""
    
    if (Test-Path $permJsonPath) {
        $permJson = Get-Content $permJsonPath -Raw
    } else {
        # Fallback embedded JSON matching install.sh
        $permJson = @'
{
  "scopes": {
    "tenant": [
      "aily:file:read",
      "aily:file:write",
      "application:application.app_message_stats.overview:readonly",
      "application:application:self_manage",
      "application:bot.menu:write",
      "cardkit:card:write",
      "contact:user.employee_id:readonly",
      "corehr:file:download",
      "docs:document.content:read",
      "event:ip_list",
      "im:chat",
      "im:chat.access_event.bot_p2p_chat:read",
      "im:chat.members:bot_access",
      "im:message",
      "im:message.group_at_msg:readonly",
      "im:message.group_msg",
      "im:message.p2p_msg:readonly",
      "im:message:readonly",
      "im:message:send_as_bot",
      "im:resource",
      "sheets:spreadsheet",
      "wiki:wiki:readonly"
    ],
    "user": [
      "aily:file:read",
      "aily:file:write",
      "im:chat.access_event.bot_p2p_chat:read"
    ]
  }
}
'@
    }
    
    Write-Color "请在飞书后台左侧菜单点击「权限管理」-> 右上角「批量导入」"
    Write-Info "权限 JSON 内容如下："
    Write-Host $permJson -ForegroundColor DarkGray
    Write-Host ""
    
    if (Copy-ToClipboard $permJson) {
        Write-Success "权限 JSON 已自动复制到剪贴板！可以直接去粘贴。"
    } else {
        Write-WarningMsg "复制到剪贴板失败，请手动选择上面的内容复制。"
    }
    
    $cont = Read-Input "批量导入完成后，按 Enter 继续 (输入 b 返回)" "" -AllowBack
    if ($cont -eq "BACK_SIGNAL") { return 4 }
    
    return 6
}

function Step-6-BotAndEvents {
    Write-Step "第 6 步：开启机器人 + 事件订阅"
    
    # 6a
    Write-Color "【6a】请在左侧菜单点击「添加应用能力」-> 找到「机器人」，点击「添加」"
    $cont = Read-Input "添加完成后，按 Enter 继续 (输入 b 返回)" "" -AllowBack
    if ($cont -eq "BACK_SIGNAL") { return 5 }
    
    # 生成配置并启动
    Write-Info "正在生成 OpenClaw 配置文件并启动网关..."
    
    $configDir = Join-Path $env:USERPROFILE ".openclaw"
    if (-not $DryRun -and -not (Test-Path $configDir)) {
        New-Item -ItemType Directory -Path $configDir | Out-Null
    }
    
    $configFile = Join-Path $configDir "openclaw.json"
    if (-not $DryRun -and (Test-Path $configFile)) {
        $bakFile = "$configFile.bak.$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Copy-Item -Path $configFile -Destination $bakFile -Force
        Write-Success "已备份旧配置：$bakFile"
    }
    
    $authToken = Get-RandomHex 24
    $port = Get-FreePort 18789
    $state.port = $port
    
    # 构建 fallbacks 逻辑 (完全匹配 install.sh)
    $primary = $state.modelId
    $fallbacks = @()
    
    if ($primary -eq "nextai-claude/claude-sonnet-4-6") {
        if ($state.groupType -eq "default" -or $state.groupType -eq "unknown") {
            $fallbacks += "nextai-openai/gpt-5.2", "nextai-gemini/gemini-3.1-pro-high", "nextai-claude/claude-opus-4-6"
        } else {
            $fallbacks += "nextai-claude/claude-opus-4-6"
        }
    } elseif ($primary -eq "nextai-claude/claude-opus-4-6") {
        if ($state.groupType -eq "default" -or $state.groupType -eq "unknown") {
            $fallbacks += "nextai-claude/claude-sonnet-4-6", "nextai-openai/gpt-5.2", "nextai-gemini/gemini-3.1-pro-high"
        } else {
            $fallbacks += "nextai-claude/claude-sonnet-4-6"
        }
    } elseif ($primary -eq "nextai-openai/gpt-5.2") {
        if ($state.groupType -eq "default" -or $state.groupType -eq "unknown") {
            $fallbacks += "nextai-claude/claude-sonnet-4-6", "nextai-gemini/gemini-3.1-pro-high"
        }
    } elseif ($primary -eq "nextai-gemini/gemini-3.1-pro-high") {
        if ($state.groupType -eq "default" -or $state.groupType -eq "unknown") {
            $fallbacks += "nextai-claude/claude-sonnet-4-6", "nextai-openai/gpt-5.2"
        }
    }
    
    # 过滤不支持的 fallback
    $filteredFallbacks = @()
    foreach ($f in $fallbacks) {
        if ($state.groupType -eq "claude" -and $f -match "nextai-claude/.*") { $filteredFallbacks += $f }
        elseif ($state.groupType -eq "gpt" -and $f -match "nextai-openai/.*") { $filteredFallbacks += $f }
        elseif ($state.groupType -eq "gemini" -and $f -match "nextai-gemini/.*") { $filteredFallbacks += $f }
        elseif ($state.groupType -eq "default" -or $state.groupType -eq "unknown") { $filteredFallbacks += $f }
    }
    
    $openclawConfig = @{
        meta = @{
            lastTouchedAt = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        }
        models = @{
            mode = "merge"
            providers = @{}
        }
        agents = @{
            defaults = @{
                model = @{
                    primary = $state.modelId
                    fallbacks = $filteredFallbacks
                }
                thinkingDefault = "high"
                timeoutSeconds = 1200
                heartbeat = @{
                    every = "45m"
                }
            }
            list = @(
                @{ id = "main" }
            )
        }
        session = @{
            resetByType = @{
                direct = @{ mode = "idle"; idleMinutes = 240 }
                dm = @{ mode = "idle"; idleMinutes = 240 }
            }
        }
        channels = @{
            feishu = @{
                enabled = $true
                dmPolicy = "pairing"
                streaming = $true
                blockStreaming = $true
                accounts = @{
                    main = @{
                        appId = $state.appId
                        appSecret = $state.appSecret
                        botName = $state.botName
                    }
                }
            }
        }
        gateway = @{
            port = $port
            mode = "local"
            bind = "loopback"
            auth = @{
                mode = "token"
                token = $authToken
            }
        }
        plugins = @{
            entries = @{
                feishu = @{ enabled = $true }
            }
        }
    }
    
    # 根据组类型分配 Provider (精确匹配 install.sh)
    if ($state.groupType -eq "default" -or $state.groupType -eq "unknown" -or $state.groupType -eq "claude") {
        $openclawConfig.models.providers["nextai-claude"] = @{
            baseUrl = "https://www.nextai-code.com"
            apiKey = $state.apiKey
            api = "anthropic-messages"
            models = @(
                @{ id="claude-sonnet-4-6"; name="Claude Sonnet 4.6"; reasoning=$false; input=@("text"); cost=@{input=0;output=0;cacheRead=0;cacheWrite=0}; contextWindow=200000; maxTokens=8192 },
                @{ id="claude-opus-4-6"; name="Claude Opus 4.6"; reasoning=$false; input=@("text"); cost=@{input=0;output=0;cacheRead=0;cacheWrite=0}; contextWindow=200000; maxTokens=8192 }
            )
        }
    }
    if ($state.groupType -eq "default" -or $state.groupType -eq "unknown" -or $state.groupType -eq "gpt") {
        $openclawConfig.models.providers["nextai-openai"] = @{
            baseUrl = "https://www.nextai-code.com/v1"
            apiKey = $state.apiKey
            api = "openai-completions"
            models = @(
                @{ id="gpt-5.2"; name="GPT-5.2"; reasoning=$false; input=@("text"); cost=@{input=0;output=0;cacheRead=0;cacheWrite=0}; contextWindow=200000; maxTokens=8192 }
            )
        }
    }
    if ($state.groupType -eq "default" -or $state.groupType -eq "unknown" -or $state.groupType -eq "gemini") {
        $openclawConfig.models.providers["nextai-gemini"] = @{
            baseUrl = "https://www.nextai-code.com/v1"
            apiKey = $state.apiKey
            api = "openai-completions"
            models = @(
                @{ id="gemini-3.1-pro-high"; name="Gemini 3 Pro"; reasoning=$false; input=@("text"); cost=@{input=0;output=0;cacheRead=0;cacheWrite=0}; contextWindow=200000; maxTokens=8192 }
            )
        }
    }
    
    # 生成带格式的 JSON (避免因为 ConvertTo-Json 参数带来的平台差异，自己拼接或使用 ConvertTo-Json 并手动保护密码)
    $jsonContent = $openclawConfig | ConvertTo-Json -Depth 10 -Compress:$false
    
    if ($DryRun) {
        Write-WarningMsg "（演练）将会写入配置文件：$configFile"
        Write-WarningMsg "（演练）配置内容预览（已隐藏 App Secret）：“渠道/模型/端口” 等信息如下："
        $maskedJson = $jsonContent -replace '"appSecret":\s*"[^"]*"', '"appSecret": "***"'
        Write-Host $maskedJson -ForegroundColor DarkGray
    } else {
        $jsonContent | Set-Content -Path $configFile -Encoding UTF8
        Write-Success "配置文件已生成：$configFile"
        
        Write-Info "正在启动 OpenClaw Gateway 服务..."
        openclaw gateway start --json 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-WarningMsg "使用服务方式启动失败，尝试直接在后台运行..."
            Start-Process openclaw -ArgumentList "gateway run --force" -WindowStyle Hidden
        }
        Start-Sleep -Seconds 3 # 给 Gateway 一点启动时间
        Write-Success "OpenClaw Gateway 启动完成 (端口: $port)"
    }
    
    # 6b
    Write-Color "`n【6b】请在左侧菜单点击「事件订阅」"
    Write-Color "1. 订阅方式选择：「长连接模式 (Long connection)」"
    Write-Color "2. 添加事件 -> 搜索并勾选「接收消息 v2.0 (im.message.receive_v1)」"
    Write-Color "   注意：如果搜不到，请检查第 5 步「权限配置」是否已导入"
    
    $cont = Read-Input "配置完成后，按 Enter 继续 (输入 b 返回)" "" -AllowBack
    if ($cont -eq "BACK_SIGNAL") { return 5 }
    
    return 7
}

function Step-7-TestAndPublish {
    Write-Step "第 7 步：发布应用并测试"
    
    Write-Color "1. 在左侧菜单点击「版本管理与发布」"
    Write-Color "2. 点击「创建版本」，填写版本号（如 1.0.0）和说明"
    Write-Color "3. 必须包含【机器人】能力"
    Write-Color "4. 保存并「申请发布」（可能需要企业管理员审核）"
    
    Write-Color "`n⏳ 等待应用发布或审核完成后："
    Write-Color "请在飞书客户端里搜索「$($state.botName)」，发送一句简单的测试消息（例如：你好）"
    Write-Color "消息发送后，OpenClaw 会在终端输出配对码（Pairing Code）"
    
    if (-not $DryRun) {
        Write-Info "您可以开启另一个终端运行 \`openclaw pairing list\` 或 \`openclaw logs\` 观察配对码"
    }
    
    $code = Read-Input "请在此输入观察到的配对码（或者输入 s 跳过，输入 b 返回）" "" -AllowBack
    if ($code -eq "BACK_SIGNAL") { return 6 }
    
    if ($code -ne "s" -and -not $DryRun) {
        Write-Info "正在自动批准配对码: $code"
        openclaw pairing approve $code
        Write-Success "配对批准完成！请回到飞书查看机器人回复。"
    }
    
    Write-Color "`n🎉 恭喜！安装和配置已全部完成。"
    
    if (-not $DryRun) {
        $autoStart = Read-Choice "是否需要设置 OpenClaw 开机自启服务？" @("y", "n") "y"
        if ($autoStart -eq "y") {
            try { openclaw gateway install } catch { Write-WarningMsg "安装开机自启失败（可稍后手动执行 openclaw gateway install）" }
            Write-Success "已尝试配置开机自启。"
        }
    }
    
    Write-Info "如需修改配置，可编辑 $env:USERPROFILE\.openclaw\openclaw.json"
    Write-Info "常用命令："
    Write-Info "  openclaw gateway status   # 查看服务状态"
    Write-Info "  openclaw gateway restart  # 重启服务"
    Write-Info "  openclaw logs             # 查看运行日志"
    
    return 999
}

# ---- 主循环执行器 ----

try {
    $currentStep = 0
    $steps = @(
        { Step-EnvCheck },
        { Step-1-RegisterNextAI },
        { Step-2-ChooseModel },
        { Step-3-CreateFeishuApp },
        { Step-4-GetAppCredentials },
        { Step-5-ConfigurePermissions },
        { Step-6-BotAndEvents },
        { Step-7-TestAndPublish }
    )
    
    while ($currentStep -ge 0 -and $currentStep -lt $steps.Count) {
        Clear-Host
        $nextStep = & $steps[$currentStep]
        $currentStep = $nextStep
    }
    
} catch {
    if ($_.Exception.GetType().Name -eq "HostException" -or $_.Exception.Message -match "PipelineStopped") {
        Write-WarningMsg "`n用户终止安装。"
    } else {
        Write-ErrorMsg "`n执行过程中发生错误: $($_.Exception.Message)"
    }
    exit 1
}
