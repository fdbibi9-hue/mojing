#!/bin/bash
# 监听服务器源码变化，防抖 30 秒后推 GitHub。
set -uo pipefail

LOG=/var/log/ziwei-github-sync.log
LOCK=/run/ziwei-github-server.lock
PATHS=(
  /opt/ziwei/ziwei-doushu/app
  /opt/ziwei/ziwei-doushu/lib
  /opt/ziwei/ziwei-doushu/components
  /opt/ziwei/ziwei-doushu/public
  /opt/ziwei-ops
  /opt/shushu-auth/src
  /opt/shushu-mail-relay
)
ARGS=()
for p in "${PATHS[@]}"; do
  [ -e "$p" ] && ARGS+=("$p")
done
if [ ${#ARGS[@]} -eq 0 ]; then
  echo "no paths to watch" >&2
  exit 1
fi

exec /usr/bin/inotifywait -m -r -q \
  -e modify,attrib,create,delete,move \
  --exclude '(^|/)(node_modules|\.next|\.next\.bak[^/]*|public/download|public/v4-data/raw|\.git|__pycache__|data|_tmp_test)(/|$)|\.bak-|config\.json' \
  --format '%w%f' \
  "${ARGS[@]}" |
while read -r _; do
  sleep 30
  /usr/bin/flock -n "$LOCK" /usr/local/sbin/ziwei-github-sync.py server >>"$LOG" 2>&1 || true
done
