#!/usr/bin/env bash
set -euo pipefail

PACKAGE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# 读取访问模式（与 start.sh/deploy.sh 保持一致）：noauth=免密（默认）/ auth=带密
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

if node "$PACKAGE_DIR/verify.mjs"; then
  echo "DSH Web 正常运行。"
  if [[ "$AUTH_MODE" == "auth" ]]; then
    echo "访问方式：需要登录（用户名 dsh）"
    echo "登录密码：$(<"$PACKAGE_DIR/.dsh-web-password")"
  else
    echo "访问方式：无需登录（免密模式）"
  fi
  echo "访问入口：MonkeyCode 右上角「预览」→ 3080（本版无公网隧道）"
else
  echo "DSH Web 尚未正常运行，请执行 ./start.sh。"
  exit 1
fi
