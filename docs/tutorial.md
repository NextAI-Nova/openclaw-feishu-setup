# 保姆级教程：用 NextAI Code + 飞书 + OpenClaw，打造你的私人 AI 助手（成本节省 90%）

> 不需要翻墙，不需要海外信用卡，10 分钟搞定，在飞书里直接和 Claude/GPT 对话。

---

## 这篇文章解决什么问题

你可能已经听说了 **OpenClaw** — 最近在开发者圈子里火起来的开源 AI Agent 框架。它可以把 Claude、GPT 等大模型变成你的私人 AI 助手，接入 Telegram、飞书、微信等各种聊天工具。

但问题来了：

- **Telegram 在国内用不了**，飞书才是大多数团队的日常工具
- **直接调用 Anthropic/OpenAI 官方 API 需要翻墙 + 海外信用卡**，还贵
- 配置过程如果没人指导，对非专业用户来说门槛不低

**这篇教程就是解决这三个问题的：**

✅ 用**飞书**作为聊天入口（国内直接用，不需要翻墙）
✅ 用 **NextAI Code** 作为 API 网关（国内直连，微信支付，**比官方省 90%+**）
✅ 用 **OpenClaw** 作为 AI Agent 引擎（开源免费，功能强大）

最终效果：在飞书里直接和 Claude Opus 4.6 / GPT-5.2 对话，成本只有官方的 **1/10 甚至更低**。

---

## 你需要准备什么

| 准备项 | 说明 | 费用 |
|--------|------|------|
| 一台服务器（或本地电脑） | 推荐 Linux 服务器，2G 内存以上即可 | 云服务器约 ¥30-50/月 |
| Docker | 用于运行 OpenClaw | 免费 |
| 飞书账号 | 用于创建机器人 | 免费 |
| NextAI Code 账号 | 用于获取 API Key | 注册免费，按使用量付费 |

---

## 第一步：注册 NextAI Code，获取 API Key

### 1.1 注册账号

访问 [NextAI Code](https://www.nextai-code.com)，支持微信扫码 / GitHub / 邮箱注册。

### 1.2 充值（可选）

新用户注册后可以先体验，需要更多用量时通过微信扫码充值，最低 ¥10 起。

**价格对比（国内用户实际成本）：**

NextAI Code 充值汇率是 **1 人民币 = 1 美元余额**（官方 API 按实际汇率约 7.2 换算），叠加平台折扣后：

| 模型 | 官方实际花费（人民币） | NextAI Code | 节省 |
|------|----------------------|-------------|------|
| Claude Opus 4.6 | ~~¥36~~/百万 token | **¥1.75** | **95%** |
| Claude Sonnet 4.6 | ~~¥21.6~~ | **¥1.05** | **95%** |
| GPT-5.2 | ~~¥12.6~~ | **¥0.875** | **93%** |

*官方价按汇率 7.2 折算人民币，NextAI Code 按 1:1 汇率 + 平台折扣价*

> 💡 选择「claude-特价」分组（0.35x 倍率），调一次 Claude Opus 官方要 ¥36，NextAI Code 只要 **¥0.6**。成本差了 **20 倍**。

### 1.3 创建 API Key

1. 登录后进入 [控制台 → 令牌管理](https://www.nextai-code.com/console/token)
2. 点击「创建令牌」
3. 复制生成的 Key（以 `sk-` 开头），**妥善保管，不要泄露**

![创建令牌页面](https://files.catbox.moe/k4hqc0.jpg)
*创建令牌页面*

![分组选择](https://files.catbox.moe/xyx9zs.jpg)
*分组选择 — 推荐 claude-特价*

---

## 第二步：安装 OpenClaw（Docker 方式）

### 2.1 安装 Docker

如果你的服务器还没有 Docker，一键安装：

```bash
curl -fsSL https://get.docker.com | sh
```

### 2.2 安装 OpenClaw

```bash
# 克隆 OpenClaw 仓库
git clone https://github.com/openclaw/openclaw.git
cd openclaw

# 运行安装向导
./docker-setup.sh
```

安装向导会引导你完成初始配置。**在选择 AI 模型提供商时，按下面的方式配置 NextAI Code：**

### 2.3 配置 NextAI Code 作为模型提供商

编辑 OpenClaw 配置文件 `~/.openclaw/openclaw.json`，在 `models.providers` 中添加：

```json
{
  "models": {
    "providers": {
      "nextai": {
        "baseUrl": "https://www.nextai-code.com",
        "apiKey": "sk-你的API Key",
        "api": "anthropic-messages",
        "models": [
          {
            "id": "claude-opus-4-6",
            "name": "Claude Opus 4.6",
            "contextWindow": 200000,
            "maxTokens": 8192
          },
          {
            "id": "claude-sonnet-4-6",
            "name": "Claude Sonnet 4.6",
            "contextWindow": 200000,
            "maxTokens": 8192
          }
        ]
      },
      "nextai-openai": {
        "baseUrl": "https://www.nextai-code.com/v1",
        "apiKey": "sk-你的API Key",
        "api": "openai-completions",
        "models": [
          {
            "id": "gpt-5.2",
            "name": "GPT-5.2",
            "contextWindow": 200000,
            "maxTokens": 8192
          }
        ]
      }
    }
  },
  "agents": {
    "defaults": {
      "model": {
        "primary": "nextai/claude-opus-4-6"
      }
    }
  }
}
```

> 💡 `baseUrl` 就是 NextAI Code 的地址，不需要翻墙就能直连。一个 API Key 同时支持 Claude 和 GPT 系列模型。

---

## 第三步：创建飞书机器人

### 3.1 安装飞书插件

```bash
docker compose run --rm openclaw-cli plugins install @openclaw/feishu
```

### 3.2 打开飞书开放平台

访问 [飞书开放平台](https://open.feishu.cn/app)，登录你的飞书账号。

### 3.3 创建企业应用

1. 点击「创建企业自建应用」
2. 填写应用名称（比如「AI 助手」）和描述
3. 选择一个图标

![创建企业自建应用](https://files.catbox.moe/wrltfy.jpg)
*创建企业自建应用*

### 3.4 获取凭证

在「凭证与基础信息」页面，复制：
- **App ID**（格式：`cli_xxx`）
- **App Secret**

![凭证与基础信息](https://files.catbox.moe/bh7yla.jpg)
*凭证与基础信息*

### 3.5 配置权限

在「权限管理」页面，点击「批量导入」，粘贴以下 JSON：

```json
{
  "scopes": {
    "tenant": [
      "aily:file:read",
      "aily:file:write",
      "application:application.app_message_stats.overview:readonly",
      "application:application:self_manage",
      "application:bot.menu:write",
      "contact:user.employee_id:readonly",
      "corehr:file:download",
      "event:ip_list",
      "im:chat.access_event.bot_p2p_chat:read",
      "im:chat.members:bot_access",
      "im:message",
      "im:message.group_at_msg:readonly",
      "im:message.p2p_msg:readonly",
      "im:message:readonly",
      "im:message:send_as_bot",
      "im:resource"
    ],
    "user": [
      "aily:file:read",
      "aily:file:write",
      "im:chat.access_event.bot_p2p_chat:read"
    ]
  }
}
```

![批量导入权限](https://files.catbox.moe/3fbcin.jpg)
*批量导入权限 — 删除默认内容，粘贴 JSON*

![确认导入权限](https://files.catbox.moe/56fm8k.jpg)
*确认导入权限*

### 3.6 开启机器人能力

在「应用能力」→「机器人」中：
1. 开启机器人能力
2. 设置机器人名称

![添加机器人能力](https://files.catbox.moe/vigd16.jpg)
*添加机器人能力*

![机器人能力页面](https://files.catbox.moe/nwoaxp.jpg)
*机器人能力页面*

![填写机器人名称](https://files.catbox.moe/i5lkju.jpg)
*填写机器人名称*

### 3.7 配置事件订阅

> ⚠️ 在这一步之前，先确保 OpenClaw 已经配置好飞书渠道（下一步会讲）

在「事件订阅」中：
1. 选择「使用长连接接收事件」（WebSocket 方式）
2. 添加事件：`im.message.receive_v1`

![订阅方式未配置](https://files.catbox.moe/qrpr99.jpg)
*订阅方式未配置*

![选择长连接并保存](https://files.catbox.moe/lgs09z.jpg)
*选择长连接并保存*

![添加事件](https://files.catbox.moe/uymdv0.jpg)
*添加 im.message.receive_v1*

### 3.8 发布应用

1. 在「版本管理与发布」中创建版本
2. 提交审核并发布
3. 等待管理员审批（企业内部应用通常自动通过）

![创建版本](https://files.catbox.moe/ask7qj.jpg)
*创建版本*

![发布](https://files.catbox.moe/rb57nh.jpg)
*企业内部应用通常免审核，提交后即可上线*

---

## 第四步：在 OpenClaw 中配置飞书

### 4.1 通过命令行配置

```bash
docker compose run --rm openclaw-cli channels add
```

选择 **Feishu**，然后输入你的 App ID 和 App Secret。

### 4.2 或者直接编辑配置文件

在 `~/.openclaw/openclaw.json` 中添加飞书渠道：

```json
{
  "channels": {
    "feishu": {
      "enabled": true,
      "dmPolicy": "open",
      "accounts": {
        "main": {
          "appId": "cli_你的AppID",
          "appSecret": "你的AppSecret",
          "botName": "AI 助手"
        }
      }
    }
  }
}
```

### 4.3 重启 OpenClaw

```bash
docker compose restart openclaw-gateway
```

---

## 第五步：开始使用！

### 5.1 在飞书中找到你的机器人

打开飞书，搜索你创建的机器人名称，发送一条消息试试。

### 5.2 首次配对

默认情况下，首次对话需要配对验证。在服务器上运行：

```bash
docker compose run --rm openclaw-cli pairing approve feishu <配对码>
```

配对成功后就可以正常对话了。

![飞书对话效果](https://files.catbox.moe/p39wp5.jpg)
*飞书对话效果*

### 5.3 日常使用

- **私聊机器人**：直接发消息，就像和真人聊天一样
- **群聊中使用**：@机器人 + 你的问题
- **切换模型**：发送 `/model` 查看和切换可用模型
- **重置对话**：发送 `/reset`

---

## 成本到底能省多少？

以一个中度使用的开发者为例（每天和 AI 对话 50 轮，每轮 1000 token）：

| 方案 | 月成本 | 说明 |
|------|--------|------|
| Claude 官方 API（Opus 4.6）| ~¥320/月 | 需翻墙 + 海外信用卡 |
| NextAI Code（标准价）| ~¥16/月 | 国内直连，微信支付，1:1 汇率 |
| **NextAI Code（特价分组）**| **~¥5/月** | 选择 claude-特价分组 |

**从 ¥320 降到 ¥5，节省超 98%。** 不需要翻墙，不需要海外支付方式。

---

## 常见问题

**Q: NextAI Code 和直接调用官方 API 有什么区别？**

NextAI Code 是一个 API 网关平台，它帮你处理了海外 API 的连接问题。你用的还是 Claude、GPT 的官方模型，只是通过 NextAI Code 的国内节点转发，所以不需要翻墙。

**Q: 数据安全吗？**

NextAI Code 是独立的第三方平台，不存储你的对话内容。OpenClaw 的对话数据保存在你自己的服务器上。

**Q: 除了飞书，还能接入其他平台吗？**

当然可以。OpenClaw 支持 Telegram、Discord、Slack、微信等多种平台。飞书只是最适合国内用户的选择之一。

**Q: 服务器配置要求高吗？**

不高。2G 内存的云服务器就够了。OpenClaw 本身很轻量，主要的计算在云端模型那边完成。

---

## 总结

| 组件 | 作用 | 费用 |
|------|------|------|
| **OpenClaw** | AI Agent 引擎，接入各种聊天平台 | 免费开源 |
| **飞书** | 聊天入口，国内直接使用 | 免费 |
| **NextAI Code** | API 网关，提供低成本的模型接入 | 按量付费，比官方省 90%+ |

三件套组合起来，你就拥有了一个：
- ✅ 不需要翻墙的
- ✅ 在飞书里随时可用的
- ✅ 成本只有官方 1/10 的
- ✅ 支持 Claude + GPT + Gemini 多模型的

**私人 AI 助手。**

---

📎 相关链接：
- NextAI Code：https://www.nextai-code.com
- NextAI Code 帮助文档：https://docs.nextai-code.com/help
- OpenClaw GitHub：https://github.com/openclaw/openclaw
- OpenClaw 飞书文档：https://docs.openclaw.ai/channels/feishu
- 飞书开放平台：https://open.feishu.cn/app

---

*有问题？欢迎加入我们的微信交流群（文末扫码），或在 NextAI Code 帮助文档中查找更多配置指南。*
