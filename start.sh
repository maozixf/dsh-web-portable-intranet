#!/usr/bin/env bash
set -euo pipefail

PACKAGE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME_DIR="$PACKAGE_DIR/.runtime"
LOG_DIR="$PACKAGE_DIR/logs"
PASSWORD_FILE="$PACKAGE_DIR/.dsh-web-password"

# ============ 持久化配置（整个包目录位于魔搭/MonkeyCode 持久盘，以下内容回收后全部保留）============
DSH_DATA_DIR="$PACKAGE_DIR/dsh-data"        # dsh 用户数据：会话历史/配置/凭据（DSH_HOME）
DSH_RUNTIME_DIR="$PACKAGE_DIR/runtime/dsh"  # dsh 程序本体（npm --prefix 安装，不装系统盘）
DSH_BIN="$DSH_RUNTIME_DIR/node_modules/.bin/dsh"
export DSH_HOME="$DSH_DATA_DIR"
# ========================================================================================

# ============ 访问模式：noauth=免密（默认）/ auth=带密 ============
# 单一事实来源：本目录 .dsh-auth-mode（由 deploy.sh 首次询问或 ./deploy.sh auth|noauth 写入）
AUTH_MODE="noauth"
if [[ -f "$PACKAGE_DIR/.dsh-auth-mode" ]]; then
  FILE_MODE="$(<"$PACKAGE_DIR/.dsh-auth-mode")"
  if [[ "$FILE_MODE" == "auth" || "$FILE_MODE" == "noauth" ]]; then
    AUTH_MODE="$FILE_MODE"
  fi
fi
if [[ "$AUTH_MODE" == "noauth" ]]; then
  export DSH_PROXY_NO_AUTH=1
else
  export DSH_PROXY_NO_AUTH=0
fi
# ========================================================================================

mkdir -p "$RUNTIME_DIR" "$LOG_DIR" "$DSH_RUNTIME_DIR"

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
  echo "错误：系统没有 Node.js/npm。需要 Node.js 22。"
  exit 1
fi

if [[ ! -s "$PASSWORD_FILE" ]]; then
  node -e "process.stdout.write(require('node:crypto').randomBytes(20).toString('hex'))" > "$PASSWORD_FILE"
  chmod 600 "$PASSWORD_FILE"
fi

# 首次部署：把系统盘旧数据（/root/.dsh）整体迁移到持久目录，历史会话/配置不丢
if [[ -d "$HOME/.dsh" ]] && [[ ! -f "$DSH_HOME/settings.yaml" ]]; then
  echo "检测到旧数据目录 $HOME/.dsh，正在迁移到持久目录 $DSH_HOME……"
  mkdir -p "$DSH_HOME"
  cp -a "$HOME/.dsh/." "$DSH_HOME/" 2>/dev/null || true
  rm -rf "$DSH_HOME/profiles/node_modules"   # 依赖链接由 dsh 启动时自动重建
fi

is_alive() {
  local pid_file="$1"
  [[ -s "$pid_file" ]] || return 1
  local pid
  pid="$(<"$pid_file")"
  [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
}

wait_for_url() {
  local url="$1"
  local attempts="${2:-90}"
  for ((index = 1; index <= attempts; index++)); do
    if node -e "fetch(process.argv[1]).then(() => process.exit(0)).catch(() => process.exit(1))" "$url"; then
      return 0
    fi
    sleep 1
  done
  return 1
}

ensure_dsh_cmd() {
  # 优先复用持久目录里的 dsh（容器回收后仍在，零下载直接启动）
  if [[ -x "$DSH_BIN" ]]; then
    echo "使用持久目录中的 dsh（$("$DSH_BIN" --version 2>/dev/null | head -1 || echo 未知版本)）" >&2
    printf '%s\n' "$DSH_BIN"
    return
  fi
  echo "持久目录未安装 dsh，正在安装到 $DSH_RUNTIME_DIR（国内镜像加速）……" >&2
  # 优先用国内镜像源（npmmirror），失败回退官方源；均安装到持久目录，不碰系统盘
  if npm install --prefix "$DSH_RUNTIME_DIR" --registry=https://registry.npmmirror.com "@deepseek-ai/dsh@latest" >/dev/null 2>&1 \
    && [[ -x "$DSH_BIN" ]]; then
    printf '%s\n' "$DSH_BIN"
    return
  fi
  if npm install --prefix "$DSH_RUNTIME_DIR" "@deepseek-ai/dsh@latest" >/dev/null 2>&1 \
    && [[ -x "$DSH_BIN" ]]; then
    printf '%s\n' "$DSH_BIN"
  else
    echo "错误：dsh 安装失败，请检查网络后重试。" >&2
    exit 1
  fi
}

if ! is_alive "$RUNTIME_DIR/dsh.pid"; then
  DSH_CMD="$(ensure_dsh_cmd)"
  echo "正在启动 DSH（$DSH_CMD），请稍候……"
  # shellcheck disable=SC2086
  nohup "$DSH_CMD" web --host 127.0.0.1 --port 3081 \
    > "$LOG_DIR/dsh.log" 2>&1 < /dev/null &
  echo "$!" > "$RUNTIME_DIR/dsh.pid"
fi

if ! wait_for_url "http://127.0.0.1:3081/" 120; then
  echo "DSH 启动失败，请查看：$LOG_DIR/dsh.log"
  exit 1
fi

# 模式切换检测：代理已在运行但模式与当前设置不一致时自动重启（无需先 ./stop.sh）
if is_alive "$RUNTIME_DIR/proxy.pid"; then
  RUNNING_MODE="$(<"$RUNTIME_DIR/proxy.mode" 2>/dev/null || true)"
  if [[ "$RUNNING_MODE" != "$AUTH_MODE" ]]; then
    echo "访问模式已切换（$([[ "$AUTH_MODE" == "auth" ]] && echo "带密" || echo "免密")），正在重启网页入口……"
    kill "$(<"$RUNTIME_DIR/proxy.pid")" 2>/dev/null || true
    : > "$RUNTIME_DIR/proxy.pid"
    sleep 1
  fi
fi

if ! is_alive "$RUNTIME_DIR/proxy.pid"; then
  if [[ "$AUTH_MODE" == "auth" ]]; then
    echo "正在启动网页入口（带密模式，用户名 dsh，密码见 .dsh-web-password）……"
  else
    echo "正在启动网页入口（免密模式，无需密码）……"
  fi
  nohup env DSH_PROXY_HOST=0.0.0.0 node "$PACKAGE_DIR/dsh-auth-proxy.mjs" \
    > "$LOG_DIR/proxy.log" 2>&1 < /dev/null &
  echo "$!" > "$RUNTIME_DIR/proxy.pid"
  echo "$AUTH_MODE" > "$RUNTIME_DIR/proxy.mode"
fi

if ! wait_for_url "http://127.0.0.1:3080/" 30; then
  echo "网页入口启动失败，请查看：$LOG_DIR/proxy.log"
  exit 1
fi

node "$PACKAGE_DIR/verify.mjs"

echo
echo "DSH Web 已启动。"
echo "dsh 程序与全部数据（会话/配置/凭据）均保存在本目录（持久盘）。"
echo "容器回收后，再运行一次 ./deploy.sh 即可零下载恢复。"
echo "访问信息（用户名/密码）由 ./deploy.sh 完成后统一显示。"
