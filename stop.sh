#!/usr/bin/env bash
set -euo pipefail

PACKAGE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME_DIR="$PACKAGE_DIR/.runtime"

stop_pid() {
  local name="$1"
  local pid_file="$2"
  [[ -s "$pid_file" ]] || return 0
  local pid
  pid="$(<"$pid_file")"
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    kill -TERM "$pid"
    echo "已停止：$name"
  fi
  : > "$pid_file"
}

stop_pid "网页入口" "$RUNTIME_DIR/proxy.pid"
stop_pid "DSH" "$RUNTIME_DIR/dsh.pid"
