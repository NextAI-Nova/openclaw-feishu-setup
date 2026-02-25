#!/usr/bin/env bash

# OpenClaw + Feishu one-click setup wizard (macOS / Linux)
# Notes:
# - All user-facing messages are in Chinese.
# - Comments are in English for maintainability.

set -Eeuo pipefail

# If stdin is a pipe (e.g. curl | bash), redirect stdin from /dev/tty
# so interactive reads work. If /dev/tty is unavailable, skip (pipe testing).
if ! [ -t 0 ] && [ -e /dev/tty ]; then
  exec 0</dev/tty
fi

# -----------------------------
# Globals
# -----------------------------
DRY_RUN=0
UNINSTALL=0

OS_NAME=""
ARCH_NAME=""

STATE_DIR="${HOME}/.openclaw"
CONFIG_PATH="${STATE_DIR}/openclaw.json"

NEXTAI_API_KEY=""
NEXTAI_GROUP=""        # default|claude|gpt|gemini|unknown
MODEL_CHOICE_KEY=""    # provider/model, e.g. nextai-claude/claude-sonnet-4-6

FEISHU_APP_ID=""
FEISHU_APP_SECRET=""
FEISHU_BOT_NAME="AI助手"

GATEWAY_PORT="18789"
GATEWAY_TOKEN=""

# Embedded permissions JSON (from /tmp/openclaw-feishu-setup/feishu-permissions.json)
FEISHU_PERMISSIONS_JSON='{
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
}'

# -----------------------------
# Colors & printing
# -----------------------------
if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'
  C_RED=$'\033[31m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'
  C_BOLD=$'\033[1m'
else
  C_RESET=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_BOLD=""
fi

info()  { printf "%s%s[信息]%s %s\n" "$C_BLUE" "$C_BOLD" "$C_RESET" "$*"; }
ok()    { printf "%s%s[成功]%s %s\n" "$C_GREEN" "$C_BOLD" "$C_RESET" "$*"; }
warn()  { printf "%s%s[提示]%s %s\n" "$C_YELLOW" "$C_BOLD" "$C_RESET" "$*"; }
err()   { printf "%s%s[错误]%s %s\n" "$C_RED" "$C_BOLD" "$C_RESET" "$*" >&2; }

die() {
  err "$*"
  exit 1
}

# -----------------------------
# Traps
# -----------------------------
on_interrupt() {
  echo
  warn "你按下了 Ctrl+C。安装向导已停止。"
  warn "如果你已经完成到写入配置文件/启动网关的步骤："
  warn "- 配置文件位置：${CONFIG_PATH}"
  warn "- 你可以稍后重新运行脚本继续（或用 --uninstall 进行清理）"
  exit 130
}
trap on_interrupt INT

on_error() {
  local exit_code=$?
  local line_no=${1:-"?"}
  err "脚本在第 ${line_no} 行发生错误（退出码 ${exit_code}）。"
  err "建议你把上面最后几行输出复制出来，我们可以一起排查。"
  exit "$exit_code"
}
trap 'on_error $LINENO' ERR

# -----------------------------
# Utilities
# -----------------------------
usage() {
  cat <<'EOF'
OpenClaw + 飞书 一键安装向导（macOS / Linux）

用法：
  bash install.sh            # 正常安装（交互式向导）
  bash install.sh --dry-run  # 演练模式：走完整流程，但不安装、不写文件、不启动服务
  bash install.sh --uninstall# 卸载清理（会提示确认）

交互技巧：
  - 在每一步需要输入时：输入 b 可以返回上一步
  - 随时 Ctrl+C 可优雅退出
EOF
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "缺少命令：$1。请先安装后再运行。"
}

is_macos() { [[ "$(uname -s)" == "Darwin" ]]; }
is_linux() { [[ "$(uname -s)" == "Linux" ]]; }

have_cmd() { command -v "$1" >/dev/null 2>&1; }

run_cmd() {
  # Run a command or echo it in dry-run mode.
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf "%s%s[演练]%s %s\n" "$C_YELLOW" "$C_BOLD" "$C_RESET" "$*"
    return 0
  fi
  eval "$@"
}

sudo_cmd() {
  # Use sudo when not root.
  if [[ "$(id -u)" -eq 0 ]]; then
    run_cmd "$*"
  else
    if ! have_cmd sudo; then
      die "需要 sudo 才能继续，但系统未安装 sudo。请用 root 运行，或先安装 sudo。"
    fi
    run_cmd "sudo $*"
  fi
}

open_url() {
  local url="$1"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    warn "（演练）将会打开浏览器：${url}"
    return 0
  fi

  if is_macos && have_cmd open; then
    open "$url" >/dev/null 2>&1 || true
  elif is_linux && have_cmd xdg-open; then
    xdg-open "$url" >/dev/null 2>&1 || true
  else
    warn "我没找到可用的自动打开命令（open/xdg-open）。请你手动打开：${url}"
  fi
}

copy_to_clipboard() {
  # Copy stdin to clipboard, best-effort.
  if [[ "$DRY_RUN" -eq 1 ]]; then
    warn "（演练）将会把权限 JSON 复制到剪贴板。"
    return 0
  fi

  if is_macos && have_cmd pbcopy; then
    pbcopy
    return 0
  fi

  # Linux clipboard tools
  if have_cmd wl-copy; then
    wl-copy
    return 0
  fi
  if have_cmd xclip; then
    xclip -selection clipboard
    return 0
  fi
  if have_cmd xsel; then
    xsel --clipboard --input
    return 0
  fi

  return 1
}

json_escape() {
  # Escape a string for JSON value.
  # shellcheck disable=SC2001
  printf '%s' "$1" | sed \
    -e 's/\\/\\\\/g' \
    -e 's/"/\\"/g' \
    -e 's/\r/\\r/g' \
    -e 's/\n/\\n/g'
}

prompt_line() {
  # Prompt for a single-line input. Returns:
  # - echoes value to stdout
  # - returns 0 normal
  # - returns 2 when user enters 'b'
  # NOTE: prompt text goes to stderr so it's visible even inside $()
  local prompt="$1"
  local default_value="${2:-}"
  local value

  while true; do
    if [[ -n "$default_value" ]]; then
      printf "%s" "$prompt" >&2
      printf "%s" " [${default_value}]: " >&2
    else
      printf "%s" "$prompt" >&2
      printf "%s" ": " >&2
    fi

    IFS= read -r value || return 1

    if [[ "$value" == "b" || "$value" == "B" ]]; then
      return 2
    fi

    if [[ -z "$value" && -n "$default_value" ]]; then
      value="$default_value"
    fi

    printf '%s' "$value"
    return 0
  done
}

prompt_secret() {
  # Prompt for a secret input (no echo). Returns 2 for back.
  local prompt="$1"
  local value

  while true; do
    printf "%s: " "$prompt" >&2
    IFS= read -r -s value || return 1
    echo >&2

    if [[ "$value" == "b" || "$value" == "B" ]]; then
      return 2
    fi

    if [[ -z "$value" ]]; then
      warn "不能为空，请重试（或输入 b 返回上一步）。" >&2
      continue
    fi

    printf '%s' "$value"
    return 0
  done
}

press_enter_or_back() {
  local tip="${1:-完成后按 Enter 继续；输入 b 返回上一步}"
  while true; do
    printf "%s" "$tip" >&2
    printf "%s" ": " >&2
    local v
    IFS= read -r v || return 1
    if [[ "$v" == "b" || "$v" == "B" ]]; then
      return 2
    fi
    return 0
  done
}

# -----------------------------
# Environment checks & installs
# -----------------------------
detect_platform() {
  OS_NAME="$(uname -s)"
  ARCH_NAME="$(uname -m)"

  if is_macos; then
    ok "操作系统：macOS（${ARCH_NAME}）"
  elif is_linux; then
    ok "操作系统：Linux（${ARCH_NAME}）"
  else
    die "暂不支持的系统：${OS_NAME}。"
  fi
}

check_network() {
  info "正在做一个快速网络检查（不通过也不一定代表有问题）…"
  local urls=(
    "https://www.nextai-code.com"
    "https://open.feishu.cn"
  )

  if ! have_cmd curl; then
    warn "未找到 curl，跳过网络检查。"
    return 0
  fi

  local u
  for u in "${urls[@]}"; do
    if curl -fsSI --max-time 6 "$u" >/dev/null 2>&1; then
      ok "可访问：$u"
    else
      warn "访问失败或超时：${u}（如你在代理/公司网络环境，可能需要调整网络后再试）"
    fi
  done
}

version_ge() {
  # Compare versions: returns 0 if $1 >= $2
  # Works with x.y.z
  local v1="$1" v2="$2"
  local IFS=.
  local a1 a2 a3 b1 b2 b3
  read -r a1 a2 a3 <<<"${v1}"
  read -r b1 b2 b3 <<<"${v2}"
  a2=${a2:-0}; a3=${a3:-0}
  b2=${b2:-0}; b3=${b3:-0}

  if (( a1 > b1 )); then return 0; fi
  if (( a1 < b1 )); then return 1; fi
  if (( a2 > b2 )); then return 0; fi
  if (( a2 < b2 )); then return 1; fi
  if (( a3 >= b3 )); then return 0; fi
  return 1
}

get_node_major() {
  if ! have_cmd node; then
    echo "0"
    return 0
  fi
  local v
  v="$(node -v 2>/dev/null | sed 's/^v//')" || true
  echo "${v%%.*}"
}

ensure_brew() {
  if have_cmd brew; then
    return 0
  fi

  warn "未检测到 Homebrew（brew）。macOS 上建议用 brew 安装 Node.js。"
  warn "接下来会执行官方安装脚本（需要你输入密码授权）。"
  local ans
  ans="$(prompt_line "是否现在安装 Homebrew？输入 y 继续" "y")" || true
  if [[ "$ans" != "y" && "$ans" != "Y" ]]; then
    die "你选择不安装 brew。请先手动安装 Node.js ≥ 22 后再运行脚本。"
  fi

  sudo_cmd "true" >/dev/null 2>&1 || true
  run_cmd "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""

  if ! have_cmd brew; then
    # Try common brew shellenv location
    if [[ -x /opt/homebrew/bin/brew ]]; then
      eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -x /usr/local/bin/brew ]]; then
      eval "$(/usr/local/bin/brew shellenv)"
    fi
  fi

  have_cmd brew || die "brew 安装似乎失败了。请手动安装 Homebrew 后重试。"
}

install_node_macos() {
  ensure_brew
  info "正在安装/升级 Node.js（要求 ≥ 22）…"

  # Prefer node@22 but keep it simple.
  run_cmd "brew install node@22" || true

  # Ensure this shell can find node@22 first.
  if [[ "$DRY_RUN" -eq 0 ]]; then
    local prefix
    prefix="$(brew --prefix node@22 2>/dev/null || true)"
    if [[ -n "$prefix" && -d "$prefix/bin" ]]; then
      export PATH="$prefix/bin:$PATH"
    fi
  fi

  # Fallback: install node if node@22 is unavailable.
  if ! have_cmd node; then
    run_cmd "brew install node"
  fi
}

install_node_linux_nodesource_deb() {
  info "正在使用 NodeSource 安装 Node.js 22（Debian/Ubuntu 系）…"
  sudo_cmd "apt-get update -y"
  sudo_cmd "apt-get install -y ca-certificates curl gnupg git"
  sudo_cmd "mkdir -p /etc/apt/keyrings"

  # NodeSource setup
  sudo_cmd "bash -c 'curl -fsSL https://deb.nodesource.com/setup_22.x | bash -'"
  sudo_cmd "apt-get install -y nodejs"
}

install_node_linux_nodesource_rpm() {
  info "正在使用 NodeSource 安装 Node.js 22（RHEL/CentOS/Fedora 系）…"
  sudo_cmd "bash -c 'curl -fsSL https://rpm.nodesource.com/setup_22.x | bash -'"

  if have_cmd dnf; then
    sudo_cmd "dnf install -y nodejs git"
  else
    sudo_cmd "yum install -y nodejs git"
  fi
}

install_node_linux_pkg() {
  # Best-effort for distros not supported by NodeSource scripts.
  if have_cmd pacman; then
    info "检测到 Arch 系，尝试用 pacman 安装 Node.js…"
    sudo_cmd "pacman -Sy --noconfirm nodejs npm"
    return 0
  fi

  if have_cmd zypper; then
    info "检测到 openSUSE 系，尝试用 zypper 安装 Node.js…"
    sudo_cmd "zypper --non-interactive install nodejs22 npm22" || \
      sudo_cmd "zypper --non-interactive install nodejs npm" || true
    return 0
  fi

  if have_cmd apk; then
    info "检测到 Alpine，尝试用 apk 安装 Node.js…"
    sudo_cmd "apk add --no-cache nodejs npm"
    return 0
  fi

  return 1
}

ensure_node() {
  local major
  major="$(get_node_major)"
  if [[ "$major" -ge 22 ]]; then
    ok "Node.js 已安装：$(node -v)"
    return 0
  fi

  warn "Node.js 未安装或版本过低（需要 ≥ 22）。"
  if is_macos; then
    install_node_macos
  else
    if have_cmd apt-get; then
      install_node_linux_nodesource_deb
    elif have_cmd dnf || have_cmd yum; then
      install_node_linux_nodesource_rpm
    else
      warn "未检测到 apt/dnf/yum。将尝试用发行版包管理器安装（尽力而为）。"
      install_node_linux_pkg || die "无法自动安装 Node.js。请手动安装 Node.js ≥ 22 后重试。"
    fi
  fi

  local major2
  major2="$(get_node_major)"
  [[ "$major2" -ge 22 ]] || die "Node.js 安装后版本仍不足（当前：$(node -v 2>/dev/null || echo 未安装)）。"
  ok "Node.js 安装完成：$(node -v)"
}

ensure_openclaw() {
  need_cmd npm

  if have_cmd openclaw; then
    local v
    v="$(openclaw --version 2>/dev/null || true)"
    ok "已检测到 OpenClaw：${v:-未知版本}"

    local ans
    ans="$(prompt_line "是否检查并升级到最新版 OpenClaw？(y/n)" "n")" || true
    if [[ "$ans" == "y" || "$ans" == "Y" ]]; then
      info "正在升级 OpenClaw…"
      # Some environments require sudo for global npm install
      sudo_cmd "npm install -g openclaw@latest"
      ok "OpenClaw 已升级：$(openclaw --version 2>/dev/null || true)"
    else
      info "跳过升级。"
    fi
    return 0
  fi

  info "未检测到 OpenClaw，正在安装 openclaw@latest…"
  sudo_cmd "npm install -g openclaw@latest"
  have_cmd openclaw || die "OpenClaw 安装后仍未找到 openclaw 命令。请检查 npm 全局安装路径。"
  ok "OpenClaw 安装完成：$(openclaw --version 2>/dev/null || true)"
}

# -----------------------------
# Config generation
# -----------------------------
choose_port() {
  # Best-effort port selection: try 18789, otherwise random.
  local p="18789"

  port_in_use() {
    local port="$1"
    if have_cmd lsof; then
      lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1 && return 0 || return 1
    fi
    if have_cmd ss; then
      ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE ":${port}$" && return 0 || return 1
    fi
    if have_cmd netstat; then
      netstat -ltn 2>/dev/null | awk '{print $4}' | grep -qE ":${port}$" && return 0 || return 1
    fi
    return 1
  }

  if port_in_use "$p"; then
    warn "默认端口 ${p} 似乎已被占用，正在为你随机选择一个端口…"
    # Random port range 18000-19999
    local try
    for try in {1..50}; do
      p="$((18000 + RANDOM % 2000))"
      if ! port_in_use "$p"; then
        break
      fi
    done
  fi

  GATEWAY_PORT="$p"
}

gen_token() {
  if have_cmd openssl; then
    openssl rand -hex 24
    return 0
  fi
  if have_cmd shasum; then
    printf '%s' "${RANDOM}${RANDOM}$(date +%s)" | shasum -a 256 | awk '{print $1}' | cut -c1-48
    return 0
  fi
  if have_cmd sha256sum; then
    printf '%s' "${RANDOM}${RANDOM}$(date +%s)" | sha256sum | awk '{print $1}' | cut -c1-48
    return 0
  fi
  printf '%s' "token-$(date +%s)-${RANDOM}${RANDOM}"
}

build_models_json() {
  # Build the providers JSON based on NEXTAI_GROUP.
  # Outputs JSON object for "providers".

  local apiKeyEsc
  apiKeyEsc="$(json_escape "$NEXTAI_API_KEY")"

  local providers=""

  if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" || "$NEXTAI_GROUP" == "claude" ]]; then
    providers+=$'\n      "nextai-claude": {'
    providers+=$'\n        "baseUrl": "https://www.nextai-code.com",'
    providers+="
        \"apiKey\": \"${apiKeyEsc}\","
    providers+=$'\n        "api": "anthropic-messages",'
    providers+=$'\n        "models": ['
    providers+=$'\n          {"id":"claude-sonnet-4-6","name":"Claude Sonnet 4.6","reasoning":false,"input":["text"],"cost":{"input":0,"output":0,"cacheRead":0,"cacheWrite":0},"contextWindow":200000,"maxTokens":8192},'
    providers+=$'\n          {"id":"claude-opus-4-6","name":"Claude Opus 4.6","reasoning":false,"input":["text"],"cost":{"input":0,"output":0,"cacheRead":0,"cacheWrite":0},"contextWindow":200000,"maxTokens":8192}'
    providers+=$'\n        ]'
    providers+=$'\n      }'
  fi

  if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" || "$NEXTAI_GROUP" == "gpt" ]]; then
    if [[ -n "$providers" ]]; then providers+=$',\n'; fi
    providers+=$'\n      "nextai-openai": {'
    providers+=$'\n        "baseUrl": "https://www.nextai-code.com/v1",'
    providers+="
        \"apiKey\": \"${apiKeyEsc}\","
    providers+=$'\n        "api": "openai-completions",'
    providers+=$'\n        "models": ['
    providers+=$'\n          {"id":"gpt-5.2","name":"GPT-5.2","reasoning":false,"input":["text"],"cost":{"input":0,"output":0,"cacheRead":0,"cacheWrite":0},"contextWindow":200000,"maxTokens":8192}'
    providers+=$'\n        ]'
    providers+=$'\n      }'
  fi

  if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" || "$NEXTAI_GROUP" == "gemini" ]]; then
    if [[ -n "$providers" ]]; then providers+=$',\n'; fi
    providers+=$'\n      "nextai-gemini": {'
    providers+=$'\n        "baseUrl": "https://www.nextai-code.com/v1",'
    providers+="
        \"apiKey\": \"${apiKeyEsc}\","
    providers+=$'\n        "api": "openai-completions",'
    providers+=$'\n        "models": ['
    providers+=$'\n          {"id":"gemini-3.1-pro-high","name":"Gemini 3 Pro","reasoning":false,"input":["text"],"cost":{"input":0,"output":0,"cacheRead":0,"cacheWrite":0},"contextWindow":200000,"maxTokens":8192}'
    providers+=$'\n        ]'
    providers+=$'\n      }'
  fi

  printf '%s\n' "${providers#\n}"
}

build_fallbacks_json_array() {
  # Build fallbacks array based on choice + group.
  local primary="$MODEL_CHOICE_KEY"
  local fallbacks=()

  case "$primary" in
    nextai-claude/claude-sonnet-4-6)
      if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" ]]; then
        fallbacks+=("nextai-openai/gpt-5.2" "nextai-gemini/gemini-3.1-pro-high" "nextai-claude/claude-opus-4-6")
      else
        fallbacks+=("nextai-claude/claude-opus-4-6")
      fi
      ;;
    nextai-claude/claude-opus-4-6)
      if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" ]]; then
        fallbacks+=("nextai-claude/claude-sonnet-4-6" "nextai-openai/gpt-5.2" "nextai-gemini/gemini-3.1-pro-high")
      else
        fallbacks+=("nextai-claude/claude-sonnet-4-6")
      fi
      ;;
    nextai-openai/gpt-5.2)
      if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" ]]; then
        fallbacks+=("nextai-claude/claude-sonnet-4-6" "nextai-gemini/gemini-3.1-pro-high")
      fi
      ;;
    nextai-gemini/gemini-3.1-pro-high)
      if [[ "$NEXTAI_GROUP" == "default" || "$NEXTAI_GROUP" == "unknown" ]]; then
        fallbacks+=("nextai-claude/claude-sonnet-4-6" "nextai-openai/gpt-5.2")
      fi
      ;;
  esac

  # Remove fallbacks that are not available under group
  local filtered=()
  local f
  for f in "${fallbacks[@]}"; do
    case "$NEXTAI_GROUP" in
      claude)
        [[ "$f" == nextai-claude/* ]] && filtered+=("$f")
        ;;
      gpt)
        [[ "$f" == nextai-openai/* ]] && filtered+=("$f")
        ;;
      gemini)
        [[ "$f" == nextai-gemini/* ]] && filtered+=("$f")
        ;;
      default|unknown)
        filtered+=("$f")
        ;;
    esac
  done

  # Print JSON array
  if [[ "${#filtered[@]}" -eq 0 ]]; then
    printf '[]'
    return 0
  fi

  printf '['
  local i
  for i in "${!filtered[@]}"; do
    local valEsc
    valEsc="$(json_escape "${filtered[$i]}")"
    if [[ "$i" -gt 0 ]]; then printf ','; fi
    printf '"%s"' "$valEsc"
  done
  printf ']'
}

write_openclaw_config() {
  choose_port
  GATEWAY_TOKEN="$(gen_token)"

  local now
  now="$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date +"%Y-%m-%dT%H:%M:%SZ")"

  local appIdEsc botNameEsc secretEsc
  appIdEsc="$(json_escape "$FEISHU_APP_ID")"
  botNameEsc="$(json_escape "$FEISHU_BOT_NAME")"
  secretEsc="$(json_escape "$FEISHU_APP_SECRET")"

  local primaryEsc
  primaryEsc="$(json_escape "$MODEL_CHOICE_KEY")"

  local fallbacksJson
  fallbacksJson="$(build_fallbacks_json_array)"

  local providersJson
  providersJson="$(build_models_json)"

  local gatewayTokenEsc
  gatewayTokenEsc="$(json_escape "$GATEWAY_TOKEN")"

  local tmp
  tmp="$(mktemp)"

  # Create minimal-but-usable OpenClaw config.
  cat >"$tmp" <<EOF
{
  "meta": {
    "lastTouchedAt": "${now}"
  },
  "models": {
    "mode": "merge",
    "providers": {
${providersJson}
    }
  },
  "agents": {
    "defaults": {
      "model": {
        "primary": "${primaryEsc}",
        "fallbacks": ${fallbacksJson}
      },
      "thinkingDefault": "high",
      "timeoutSeconds": 1200,
      "heartbeat": {
        "every": "45m"
      }
    },
    "list": [
      { "id": "main" }
    ]
  },
  "session": {
    "resetByType": {
      "direct": { "mode": "idle", "idleMinutes": 240 },
      "dm": { "mode": "idle", "idleMinutes": 240 }
    }
  },
  "channels": {
    "feishu": {
      "enabled": true,
      "dmPolicy": "pairing",
      "streaming": true,
      "blockStreaming": true,
      "accounts": {
        "main": {
          "appId": "${appIdEsc}",
          "appSecret": "${secretEsc}",
          "botName": "${botNameEsc}"
        }
      }
    }
  },
  "gateway": {
    "port": ${GATEWAY_PORT},
    "mode": "local",
    "bind": "loopback",
    "auth": {
      "mode": "token",
      "token": "${gatewayTokenEsc}"
    }
  },
  "plugins": {
    "entries": {
      "feishu": { "enabled": true }
    }
  }
}
EOF

  if [[ "$DRY_RUN" -eq 1 ]]; then
    warn "（演练）将会写入配置文件：${CONFIG_PATH}"
    warn "（演练）配置内容预览（已隐藏 App Secret）：“渠道/模型/端口” 等信息如下："
    sed -e 's/"appSecret": "[^"]*"/"appSecret": "***"/g' "$tmp" | head -n 120
    rm -f "$tmp"
    return 0
  fi

  mkdir -p "$STATE_DIR"
  chmod 700 "$STATE_DIR" || true

  if [[ -f "$CONFIG_PATH" ]]; then
    local ts
    ts="$(date +%Y%m%d-%H%M%S)"
    local bak="${CONFIG_PATH}.bak.${ts}"
    cp -f "$CONFIG_PATH" "$bak"
    ok "已备份旧配置：${bak}"
  fi

  mv -f "$tmp" "$CONFIG_PATH"
  chmod 600 "$CONFIG_PATH" || true
  ok "配置文件已生成：${CONFIG_PATH}"
}

# -----------------------------
# Uninstall
# -----------------------------
do_uninstall() {
  warn "你正在执行卸载流程。"
  warn "这会尝试停止 OpenClaw 网关，并把配置文件移走（不会直接删除）。"

  local confirm
  confirm="$(prompt_line "请键入 YES 确认卸载" "")" || true
  if [[ "$confirm" != "YES" ]]; then
    die "未确认卸载，已取消。"
  fi

  if have_cmd openclaw; then
    info "正在尝试停止网关…"
    run_cmd "openclaw gateway stop" || true

    # Best-effort uninstall service if supported.
    if openclaw gateway --help 2>/dev/null | grep -qi "uninstall"; then
      run_cmd "openclaw gateway uninstall" || true
    fi
  fi

  if [[ -f "$CONFIG_PATH" ]]; then
    local ts
    ts="$(date +%Y%m%d-%H%M%S)"
    local moved="${CONFIG_PATH}.uninstalled.${ts}"
    if [[ "$DRY_RUN" -eq 1 ]]; then
      warn "（演练）将会移动配置文件：${CONFIG_PATH} -> ${moved}"
    else
      mv -f "$CONFIG_PATH" "$moved"
      ok "配置文件已移走：${moved}"
    fi
  else
    warn "未找到配置文件：${CONFIG_PATH}（跳过）"
  fi

  ok "卸载流程完成。"
}

# -----------------------------
# Steps (7-step wizard)
# -----------------------------
print_header() {
  cat <<EOF
${C_BOLD}╔══════════════════════════════════════════════╗${C_RESET}
${C_BOLD}║   🤖 OpenClaw + 飞书 一键安装向导（macOS/Linux） ║${C_RESET}
${C_BOLD}║   让 AI 助手住进你的飞书                      ║${C_RESET}
${C_BOLD}╚══════════════════════════════════════════════╝${C_RESET}
EOF
  echo
  warn "小提示：每一步输入时都可以输入 b 返回上一步。"
  warn "演练模式：--dry-run 不会真正安装/写文件/启动服务。"
  echo
}

step_1_nextai_key() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 1 步 / 共 7 步：注册 NextAI 获取 API Key"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  info "我会为你打开 NextAI 官网。注册后创建一个 API Key（形如 sk-xxx）。"
  open_url "https://www.nextai-code.com"

  cat <<'BOX'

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
BOX

  local key
  while true; do
    key="$(prompt_line "请粘贴你的 NextAI API Key（sk-xxx）" "")" || return 1
    if [[ $? -eq 2 ]]; then return 2; fi
    if [[ "$key" =~ ^sk-[A-Za-z0-9_-]{10,}$ ]]; then
      NEXTAI_API_KEY="$key"
      ok "API Key 格式看起来没问题。"
      break
    fi
    warn "看起来不像 sk- 开头的 Key。请检查后重试（或输入 b 返回上一步）。"
  done

  echo
  info "接下来选择你的 NextAI 分组类型（影响下一步可选模型）。"
  cat <<'EOF'
  [1] 默认分组 / 不确定（推荐）
  [2] Claude 特价（只用 Claude）
  [3] GPT 特价（只用 GPT）
  [4] Gemini 特价（只用 Gemini）
EOF

  while true; do
    local c
    c="$(prompt_line "请选择" "1")" || return 1
    if [[ $? -eq 2 ]]; then return 2; fi
    case "$c" in
      1) NEXTAI_GROUP="default"; break;;
      2) NEXTAI_GROUP="claude"; break;;
      3) NEXTAI_GROUP="gpt"; break;;
      4) NEXTAI_GROUP="gemini"; break;;
      *) warn "请输入 1-4（或输入 b 返回上一步）。";;
    esac
  done

  ok "已记录分组类型：${NEXTAI_GROUP}"
  return 0
}

step_2_choose_model() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 2 步 / 共 7 步：选择 AI 模型"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  info "根据你选择的分组，我会给出可用模型选项。"

  local menu=""
  case "$NEXTAI_GROUP" in
    default|unknown)
      menu=$'  [1] Claude Sonnet 4.6  ⭐ 推荐 — 聪明又快，性价比之王\n'
      menu+=$'  [2] Claude Opus 4.6         — 最强大脑，复杂任务首选\n'
      menu+=$'  [3] GPT-5.2                 — OpenAI 旗舰\n'
      ;;
    claude)
      menu=$'  [1] Claude Sonnet 4.6  ⭐ 推荐\n'
      menu+=$'  [2] Claude Opus 4.6\n'
      ;;
    gpt)
      menu=$'  [1] GPT-5.2\n'
      ;;
    gemini)
      menu=$'  [1] Gemini 3 Pro\n'
      ;;
  esac
  printf "%s" "$menu"

  while true; do
    local c
    c="$(prompt_line "请选择" "1")" || return 1
    if [[ $? -eq 2 ]]; then return 2; fi

    case "$NEXTAI_GROUP" in
      default|unknown)
        case "$c" in
          1) MODEL_CHOICE_KEY="nextai-claude/claude-sonnet-4-6"; break;;
          2) MODEL_CHOICE_KEY="nextai-claude/claude-opus-4-6"; break;;
          3) MODEL_CHOICE_KEY="nextai-openai/gpt-5.2"; break;;
          *) warn "请输入 1-3（或输入 b 返回上一步）。";;
        esac
        ;;
      claude)
        case "$c" in
          1) MODEL_CHOICE_KEY="nextai-claude/claude-sonnet-4-6"; break;;
          2) MODEL_CHOICE_KEY="nextai-claude/claude-opus-4-6"; break;;
          *) warn "请输入 1-2（或输入 b 返回上一步）。";;
        esac
        ;;
      gpt)
        case "$c" in
          1) MODEL_CHOICE_KEY="nextai-openai/gpt-5.2"; break;;
          *) warn "请输入 1（或输入 b 返回上一步）。";;
        esac
        ;;
      gemini)
        case "$c" in
          1) MODEL_CHOICE_KEY="nextai-gemini/gemini-3.1-pro-high"; break;;
          *) warn "请输入 1（或输入 b 返回上一步）。";;
        esac
        ;;
    esac
  done

  ok "已选择默认模型：${MODEL_CHOICE_KEY}"
  return 0
}

step_3_create_feishu_app() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 3 步 / 共 7 步：创建飞书应用"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  info "我会为你打开飞书开放平台。请按下面步骤创建企业自建应用。"
  open_url "https://open.feishu.cn/app"

  cat <<'EOF'

请按以下步骤操作：
  1) 用飞书扫码登录
  2) 点击「创建企业自建应用」
  3) 填写名称（例如：AI助手）
  4) 点击创建
EOF

  press_enter_or_back "完成后按 Enter 继续；输入 b 返回上一步" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi
  return 0
}

step_4_get_credentials() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 4 步 / 共 7 步：获取应用凭证"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  info "请在飞书应用的「凭证与基础信息」页面复制 App ID 和 App Secret。"

  while true; do
    local v
    v="$(prompt_line "请输入 App ID（cli_ 开头）" "")" || return 1
    if [[ $? -eq 2 ]]; then return 2; fi

    if [[ "$v" =~ ^cli_[A-Za-z0-9]+$ ]]; then
      FEISHU_APP_ID="$v"
      ok "App ID 格式正确。"
      break
    fi
    warn "App ID 一般形如 cli_xxxxx。请检查后重试（或输入 b 返回上一步）。"
  done

  local s
  s="$(prompt_secret "请输入 App Secret（输入时不会显示）")" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi
  FEISHU_APP_SECRET="$s"
  ok "已保存 App Secret（不会在屏幕上明文显示）。"

  local bn
  bn="$(prompt_line "给机器人起个名字" "AI助手")" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi
  FEISHU_BOT_NAME="$bn"

  ok "机器人名称：${FEISHU_BOT_NAME}"
  return 0
}

step_5_permissions() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 5 步 / 共 7 步：配置应用权限"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  info "接下来需要给飞书应用导入权限（批量导入）。"
  echo
  cat <<'EOF'
请在飞书开放平台按以下路径操作：
  你的应用 → 左侧菜单「权限管理」→「批量导入」
EOF

  echo
  info "下面是需要导入的权限 JSON："
  echo
  printf "%s\n" "$FEISHU_PERMISSIONS_JSON"
  echo

  if printf "%s" "$FEISHU_PERMISSIONS_JSON" | copy_to_clipboard; then
    ok "已复制到剪贴板：你可以直接在飞书页面粘贴（Ctrl+V / ⌘V）。"
  else
    warn "未能自动复制到剪贴板（你可以直接从终端复制上面的 JSON）。"
    warn "提示：Linux 可安装 xclip/xsel 或在 Wayland 下使用 wl-copy。"
  fi

  press_enter_or_back "权限导入完成后按 Enter 继续；输入 b 返回上一步" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi
  return 0
}

start_gateway() {
  info "正在启动 OpenClaw 网关（事件订阅需要网关先运行）…"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    run_cmd "openclaw gateway start"
    ok "（演练）网关将会启动。"
    return 0
  fi

  # Preferred: managed service start (systemd/launchd)
  run_cmd "openclaw gateway start" || true

  # Best-effort status check
  if openclaw gateway status >/dev/null 2>&1; then
    ok "网关已启动。"
    return 0
  fi

  warn "网关状态检查未通过（可能是当前环境不支持 systemd/launchd，例如 Docker/WSL）。"
  warn "我将尝试用前台网关命令以后台进程方式启动（best-effort）。"

  # Fallback: run gateway in background
  local out="/tmp/openclaw-gateway.out"
  local errf="/tmp/openclaw-gateway.err"
  nohup openclaw gateway >"$out" 2>"$errf" &
  sleep 2

  if openclaw gateway status >/dev/null 2>&1; then
    ok "网关已启动（后台进程模式）。"
    return 0
  fi

  warn "后台进程模式启动后仍无法确认网关状态。你可以手动排查："
  warn "- 查看日志：tail -n 200 $errf"
  warn "- 或直接前台启动：openclaw gateway"
  return 0
}

step_6_bot_and_event() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 6 步 / 共 7 步：开启机器人 + 事件订阅"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  warn "⚠️ 这一步有先后顺序，请按提示来：先开机器人能力，再启动网关，然后配置事件订阅。"
  echo

  info "第 6a 小步：开启机器人能力"
  cat <<'EOF'
在飞书开放平台：
  你的应用 → 「应用能力」→「机器人」→ 开启机器人能力
EOF

  press_enter_or_back "开启完成后按 Enter 继续；输入 b 返回上一步" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi

  # Generate config + start gateway
  info "好的，我们现在生成 OpenClaw 配置文件，并启动网关。"
  write_openclaw_config
  start_gateway

  echo
  info "第 6b 小步：配置事件订阅（长连接模式）"
  cat <<'EOF'
请在飞书开放平台：
  你的应用 → 「事件与回调」→「事件配置」

按以下要求配置：
  1) 请求方式选择：「使用长连接接收事件」  （非常关键！）
  2) 添加事件：搜索并勾选  im.message.receive_v1  （接收消息）
EOF

  press_enter_or_back "事件订阅配置完成后按 Enter 继续；输入 b 返回上一步" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi
  return 0
}

extract_pairing_code() {
  # Try to extract a pairing code from `openclaw pairing list feishu` output.
  # This is best-effort; output format may change.
  local text="$1"
  # Common pattern: alnum code 4-16
  printf '%s\n' "$text" | grep -Eo '[A-Z0-9]{4,16}' | head -n 1 || true
}

wait_for_pairing() {
  local seconds="${1:-60}"
  local start
  start="$(date +%s)"

  while true; do
    local now
    now="$(date +%s)"
    local elapsed=$(( now - start ))
    if (( elapsed >= seconds )); then
      return 1
    fi

    local out
    out="$(openclaw pairing list feishu 2>/dev/null || true)"
    local code
    code="$(extract_pairing_code "$out")"
    if [[ -n "$code" ]]; then
      printf '%s' "$code"
      return 0
    fi

    sleep 3
  done
}

step_7_publish_and_test() {
  echo
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "%s\n" "📌 第 7 步 / 共 7 步：发布应用并测试"
  printf "%s\n" "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo

  info "请在飞书开放平台发布应用："
  cat <<'EOF'
  你的应用 → 「版本管理与发布」→ 创建版本 → 填写说明 → 提交 → 发布

企业自建应用通常会很快通过。
EOF

  press_enter_or_back "发布完成后按 Enter 继续；输入 b 返回上一步" || return 1
  if [[ $? -eq 2 ]]; then return 2; fi

  echo
  info "现在请回到飞书客户端，找到机器人（${FEISHU_BOT_NAME}），发一条消息测试。"
  warn "如果你第一次私聊机器人，默认会收到一个“配对码”。我们可以尝试帮你自动检测并批准。"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    ok "（演练）到这里就结束啦：真实运行时我会尝试检测配对码并询问是否自动批准。"
  else
    info "我会等待最多 60 秒检测配对码…"
    local code
    if code="$(wait_for_pairing 60)"; then
      ok "检测到配对码：${code}"
      local ans
      ans="$(prompt_line "是否自动批准配对？(Y/n)" "Y")" || true
      if [[ "$ans" == "" || "$ans" == "Y" || "$ans" == "y" ]]; then
        run_cmd "openclaw pairing approve feishu ${code}"
        ok "已批准配对。现在可以正常对话了！"
      else
        warn "你选择手动批准。命令是：openclaw pairing approve feishu <配对码>"
      fi
    else
      warn "暂时没检测到配对码。可能原因："
      warn "- 你还没给机器人发消息"
      warn "- 飞书事件订阅尚未生效（记得创建版本并发布）"
      warn "- openclaw pairing list 输出格式变化，脚本没解析到"
      warn "你可以手动运行：openclaw pairing list feishu"
    fi
  fi

  echo
  info "最后一步：是否设置开机自启（推荐）？"
  warn "开启后，电脑重启网关会自动启动，机器人不会离线。"

  local ans2
  ans2="$(prompt_line "是否安装为开机自启服务？(Y/n)" "Y")" || true
  if [[ "$ans2" == "" || "$ans2" == "Y" || "$ans2" == "y" ]]; then
    run_cmd "openclaw gateway install" || true
    ok "已尝试安装开机自启服务。"
  else
    info "已跳过开机自启。你随时可以手动执行：openclaw gateway install"
  fi

  echo
  ok "全部完成！你的 AI 助手已经在飞书上线了。"
  echo
  cat <<EOF
${C_BOLD}常用命令：${C_RESET}
  openclaw gateway status    # 查看网关状态
  openclaw gateway restart   # 重启网关
  openclaw logs --follow     # 实时查看日志

${C_BOLD}配置摘要：${C_RESET}
  - 配置文件：${CONFIG_PATH}
  - 网关端口：${GATEWAY_PORT}
  - 默认模型：${MODEL_CHOICE_KEY}
EOF

  return 0
}

# -----------------------------
# Main
# -----------------------------
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run)
        DRY_RUN=1
        shift
        ;;
      --uninstall)
        UNINSTALL=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        err "未知参数：$1"
        usage
        exit 2
        ;;
    esac
  done
}

main_wizard() {
  print_header

  detect_platform
  check_network

  info "正在检测并安装必要环境（自动，无需你手动操作）…"
  ensure_node
  ensure_openclaw

  if [[ -f "$CONFIG_PATH" ]]; then
    warn "检测到你已有 OpenClaw 配置文件：${CONFIG_PATH}"
    warn "继续安装会在写入前自动备份旧配置。"
    local ans
    ans="$(prompt_line "是否继续？(y/n)" "y")" || true
    if [[ "$ans" != "y" && "$ans" != "Y" ]]; then
      die "你选择退出。"
    fi
  fi

  local step=1
  while true; do
    case "$step" in
      1) step_1_nextai_key; rc=$?;;
      2) step_2_choose_model; rc=$?;;
      3) step_3_create_feishu_app; rc=$?;;
      4) step_4_get_credentials; rc=$?;;
      5) step_5_permissions; rc=$?;;
      6) step_6_bot_and_event; rc=$?;;
      7) step_7_publish_and_test; rc=$?;;
      *) break;;
    esac

    if [[ "$rc" -eq 0 ]]; then
      step=$((step + 1))
      if [[ "$step" -gt 7 ]]; then
        break
      fi
    elif [[ "$rc" -eq 2 ]]; then
      if [[ "$step" -gt 1 ]]; then
        step=$((step - 1))
      else
        warn "已经是第一步了，无法再回退。"
      fi
    else
      die "流程中断。"
    fi
  done
}

parse_args "$@"

# Basic deps
need_cmd uname
need_cmd sed
need_cmd grep

if [[ "$UNINSTALL" -eq 1 ]]; then
  do_uninstall
  exit 0
fi

main_wizard
