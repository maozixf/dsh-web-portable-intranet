#!/usr/bin/env bash
# DSH Web 一键部署（无公网版，魔搭/MonkeyCode 云机）
# 只启动 DSH + 网页入口，无公网隧道；通过 MonkeyCode 右上角「预览」→ 3080 访问
set -euo pipefail

PACKAGE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME_DIR="$PACKAGE_DIR/.runtime"
LOG_DIR="$PACKAGE_DIR/logs"

mkdir -p "$RUNTIME_DIR" "$LOG_DIR"

# 访问模式：noauth=免密（默认）/ auth=带密
# 切换方式：./deploy.sh auth 或 ./deploy.sh noauth；首次部署会交互询问
MODE_ARG="${1:-}"
if [[ "$MODE_ARG" == "auth" || "$MODE_ARG" == "noauth" ]]; then
  printf '%s\n' "$MODE_ARG" > "$PACKAGE_DIR/.dsh-auth-mode"
fi

if [[ ! -f "$PACKAGE_DIR/.dsh-auth-mode" ]]; then
  echo
  echo "请选择网页入口访问模式（容器回收后自动沿用本次选择）："
  echo "  1) 免密（默认）：无需登录，任何人拿到地址即可访问"
  echo "  2) 带密：需要用户名 dsh + 密码才能访问（密码保存在 .dsh-web-password）"
  if ! read -r -p "直接回车默认 1（免密）：" MODE_CHOICE; then
    MODE_CHOICE=""
  fi
  if [[ "$MODE_CHOICE" == "2" || "$MODE_CHOICE" == "auth" ]]; then
    printf 'auth\n' > "$PACKAGE_DIR/.dsh-auth-mode"
  else
    printf 'noauth\n' > "$PACKAGE_DIR/.dsh-auth-mode"
  fi
fi

AUTH_MODE="$(<"$PACKAGE_DIR/.dsh-auth-mode")"
if [[ "$AUTH_MODE" != "auth" && "$AUTH_MODE" != "noauth" ]]; then
  AUTH_MODE="noauth"
fi
echo "当前访问模式：$([[ "$AUTH_MODE" == "auth" ]] && echo "带密（需用户名密码）" || echo "免密（无需登录）")"

echo "=============================================="
echo "  DSH Web 一键部署（无公网版）"
echo "=============================================="

# 1. 启动 DSH + 网页入口（内部处理幂等、首次安装）
echo "[1/2] 检查并启动 DSH 服务……"
"$PACKAGE_DIR/start.sh"

# 2. 完成（本版无公网隧道，仅 MonkeyCode 预览访问）
echo "[2/2] 部署完成（无公网隧道，通过 MonkeyCode 预览访问）"

echo
echo "=============================================="
echo "  ✅ 部署完成！"
echo "  🖥️ MonkeyCode 地址: 右上角「预览」→ 3080"
if [[ "$AUTH_MODE" == "auth" ]]; then
  echo "  🔐 带密模式: 用户名 dsh，密码 $(<"$PACKAGE_DIR/.dsh-web-password")"
else
  echo "  🔓 免密模式: 无需登录，浏览器打开即可访问"
fi
echo "=============================================="
echo "提示：容器重启/回收后，重新执行 ./deploy.sh 即可恢复。"
