# OpenClaw + 飞书 一键安装

> 一行命令，让 AI 助手住进你的飞书

📖 **[图文保姆级教程](docs/tutorial.md)** — 从零开始的完整指南，含截图和价格对比

这个项目提供 **macOS / Linux / Windows** 的一键安装脚本，按提示操作（全中文），自动完成环境检测、OpenClaw 安装、NextAI 模型配置，并手把手引导你在飞书开放平台创建应用、导入权限、开启事件订阅，最终让你在飞书里直接和 AI 对话。

---

## 30 秒快速开始

> 复制一条命令运行，剩下的跟着提示点点点即可。

- **macOS / Linux**：

```bash
curl -fsSL https://raw.githubusercontent.com/NextAI-Nova/openclaw-feishu-setup/main/install.sh | bash
```

- **Windows（PowerShell）**：

```powershell
irm https://raw.githubusercontent.com/NextAI-Nova/openclaw-feishu-setup/main/install.ps1 | iex
```

---

## 功能特色

- 一键安装：自动检测系统与依赖（Node.js、OpenClaw）
- 全流程中文引导：从「注册 NextAI」到「飞书应用发布」逐步提示
- 自动生成 OpenClaw 配置：创建 `~/.openclaw/openclaw.json`（已有配置会先备份）
- 模型可选：按你选择的 NextAI 分组，智能过滤可用模型
- 断点续装：检测到已有配置/安装时会提示如何处理
- 更安全的输入：App Secret 隐藏输入（不回显）
- 实用增强：
  - `--dry-run`：只演练流程，不安装/不写入/不启动
  - `--uninstall`：一键卸载清理
  - 每步可输入 `b` 回退上一步，`Ctrl + C` 优雅退出

---

## 前置条件

你需要准备：

1. **一台电脑**：macOS / Linux / Windows
2. **可访问网络**：能访问 NextAI 与飞书开放平台
3. **一个飞书账号**：用于创建「企业自建应用」
4. **一个 NextAI 账号**：用于获取 API Key

不需要你提前安装 Node.js 或 OpenClaw：脚本会自动检测并安装/升级。

---

## 详细安装步骤（跟着做就行）

脚本是「7 步交互式引导」。你只需要按提示在浏览器里点几下，然后把必要信息复制回终端。

> 提示：安装过程中脚本会自动打开网页；如果你的系统阻止弹窗/打开浏览器，请手动复制链接到浏览器打开。

### 第 0 步：运行安装脚本

按上面的"一行命令"运行后，脚本会自动完成：

- 检测系统类型（macOS / Linux / Windows）
- 检测并安装 **Node.js ≥ 22**（若缺失或版本过低）
- 检测并安装/升级 **OpenClaw**（`openclaw@latest`）

---

### 第 1 步：注册 NextAI 并获取 API Key

脚本会自动打开：

- https://www.nextai-code.com

按提示注册并创建 API Key，然后把形如 `sk-...` 的 Key 粘贴回终端。

![创建令牌页面](https://files.catbox.moe/k4hqc0.jpg)

![分组选择 — 推荐 claude-特价](https://files.catbox.moe/xyx9zs.jpg)

---

### 第 2 步：选择 AI 模型

脚本会让你选择模型，并根据你在 NextAI 选择的分组自动限制可选项，例如：

- 默认/不确定：Claude Sonnet 4.6（推荐）/ Claude Opus 4.6 / GPT-5.2
- Claude 特价：Claude Sonnet 4.6（推荐）/ Claude Opus 4.6
- GPT 特价：GPT-5.2
- Gemini 特价：Gemini 3 Pro

---

### 第 3 步：创建飞书应用

脚本会自动打开：

- https://open.feishu.cn/app

在飞书开放平台中：

1. 扫码/登录飞书
2. 点击「创建企业自建应用」
3. 填写应用名称并创建

完成后回到终端，按回车继续。

![创建企业自建应用](https://files.catbox.moe/wrltfy.jpg)

---

### 第 4 步：获取应用凭证

在应用后台找到「凭证与基础信息」，复制以下信息到终端：

- **App ID**（通常以 `cli_` 开头）
- **App Secret**（脚本会隐藏输入，不会回显）
- 机器人名称（默认：`AI助手`，可自定义）

![凭证与基础信息](https://files.catbox.moe/bh7yla.jpg)

---

### 第 5 步：配置应用权限（批量导入）

在应用后台进入：

- 「权限管理」→「批量导入」

脚本会把权限 JSON **自动复制到剪贴板**，并同时在终端打印出来。

你只需要：

1. 在「批量导入」里粘贴
2. 确认导入

![批量导入权限](https://files.catbox.moe/3fbcin.jpg)

![确认导入权限](https://files.catbox.moe/56fm8k.jpg)

---

### 第 6 步：开启机器人 + 事件订阅

这一段分两小步：

#### 6a. 开启机器人能力

在应用后台开启机器人相关能力（按脚本提示操作）。

完成后回到终端按回车继续。

![添加机器人能力](https://files.catbox.moe/vigd16.jpg)

![填写机器人名称](https://files.catbox.moe/i5lkju.jpg)

#### 6b. 配置事件订阅（长连接）

在「事件订阅」中按提示启用：

- **长连接模式**
- 订阅事件：`im.message.receive_v1`

![选择长连接并保存](https://files.catbox.moe/lgs09z.jpg)

![添加事件](https://files.catbox.moe/uymdv0.jpg)

> 此阶段脚本会生成 OpenClaw 配置，并启动 OpenClaw Gateway，准备接收飞书消息。

---

### 第 7 步：发布应用并测试

最后在飞书开放平台：

1. 创建版本
2. 发布应用
3. 在飞书里给机器人发消息测试

脚本会检测配对码并询问是否自动批准，并可选设置开机自启（`openclaw gateway install`）。

![创建版本](https://files.catbox.moe/ask7qj.jpg)

![飞书对话效果](https://files.catbox.moe/p39wp5.jpg)

---

## NextAI 分组与定价说明（很重要）

NextAI 提供 Claude / GPT / Gemini 等模型的统一 API。

- **充值汇率**：`1 人民币 = 1 美元额度`，比官方省 **86%**

创建 API Key 时需要选择「分组」，不同分组倍率不同：

- **默认分组**：**1 倍率**，支持全模型
- **Claude 特价**：**0.35 倍率**，仅限 Claude，省 **95%**
- **GPT 特价**：**0.5 倍率**，仅限 GPT，省 **93%**
- **Gemini 特价**：**1 倍率**，仅限 Gemini

选择建议：

- 只用 Claude：选「Claude 特价」最划算
- 需要多模型切换：选「默认分组」更灵活

---

## 常见问题（FAQ）

### 1）脚本会改动我电脑哪些东西？

可能会做这些事（都会在终端提示）：

- 安装/升级 Node.js（若你未安装或版本过低）
- 安装/升级 OpenClaw（全局 npm 包）
- 生成配置文件：`~/.openclaw/openclaw.json`
  - 如果已存在，会先备份为 `.bak`

### 2）App Secret 安全吗？会被上传吗？

脚本在本地收集并写入你的本地配置文件；输入时不回显。是否上传取决于你自己的电脑环境与终端历史设置。

建议：不要把终端输出截图发到公开群里，避免泄露敏感信息。

### 3）我在飞书里发消息，机器人没回复？

按这个顺序检查：

- 应用是否已「创建版本并发布」
- 是否已开启「事件订阅」且为「长连接模式」
- 是否已订阅 `im.message.receive_v1`
- OpenClaw Gateway 是否在运行（可尝试重启）：

```bash
openclaw gateway restart
```

### 4）我选了某个分组，但看不到某些模型？

这是正常的：脚本会根据分组限制可选模型。

- Claude 特价：只能选 Claude
- GPT 特价：只能选 GPT
- Gemini 特价：只能选 Gemini

### 5）可以只演练流程，不真的安装吗？

可以，使用：

- `--dry-run`：走完引导，但不真正安装/不写文件/不启动服务

> 具体用法以脚本提示为准。

### 6）中途按错了怎么办？

每一步都可以输入：

- `b`：回退上一步
- `Ctrl + C`：退出（会尽量优雅收尾）

---

## 卸载

如果你不再需要，可以使用脚本的卸载参数：

- `--uninstall`：卸载清理（以脚本提示为准）

> 温馨提示：卸载前如有自定义配置，建议先备份 `~/.openclaw/` 目录。

---

## 相关链接

- OpenClaw 官方文档：<https://docs.openclaw.ai>
- OpenClaw 社区 Discord：<https://discord.com/invite/clawd>
- NextAI：<https://www.nextai-code.com>
- 飞书开放平台：<https://open.feishu.cn>

---

## License

MIT License，详见 [LICENSE](./LICENSE)。
