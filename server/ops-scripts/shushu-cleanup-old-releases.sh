#!/usr/bin/env bash
# 自动清理旧安装包：只保留 app-version.json / ops-version.json 指向的当前版本
# 用法：DRY_RUN=1 /usr/local/sbin/shushu-cleanup-old-releases.sh
set -Eeuo pipefail

SITE="${SITE:-/opt/ziwei/ziwei-doushu}"
PUB="$SITE/public"
DL="$PUB/download/files"
APP_JSON="$PUB/app-version.json"
OPS_JSON="${OPS_JSON:-/opt/ziwei-ops/ops-version.json}"
LOG="${LOG:-/var/log/shushu-cleanup.log}"
DRY_RUN="${DRY_RUN:-0}"

mkdir -p "$(dirname "$LOG")"
exec 9>/run/shushu-cleanup.lock
if ! flock -n 9; then
  echo "cleanup already running" >&2
  exit 0
fi

log() {
  printf '[%s] %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"
}

# 日志超过 5MB 时保留最近 5000 行
if [ -f "$LOG" ] && [ "$(stat -c%s "$LOG" 2>/dev/null || echo 0)" -gt 5242880 ]; then
  tail -n 5000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi

[ -f "$APP_JSON" ] || { log "ERROR: missing $APP_JSON"; exit 1; }
[ -f "$OPS_JSON" ] || { log "ERROR: missing $OPS_JSON"; exit 1; }

mapfile -t KEEP < <(
  python3 - "$APP_JSON" "$OPS_JSON" <<'PY'
import json
import os
import sys
from urllib.parse import urlparse

names = []
for path in sys.argv[1:]:
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
    for key in ("apkUrl", "winUrl"):
        url = data.get(key) or ""
        name = os.path.basename(urlparse(url).path)
        if name:
            names.append(name)
for name in sorted(set(names)):
    print(name)
PY
)

if [ "${#KEEP[@]}" -eq 0 ]; then
  log "ERROR: no current package names parsed from manifests; abort"
  exit 1
fi

# 当前版本至少要有一份可用：本地 public / download/files，或 CDN 节点（三机分流后当前包只存于快快云）
for name in "${KEEP[@]}"; do
  found=0
  for dir in "$PUB" "$DL"; do
    [ -f "$dir/$name" ] && found=1
  done
  if [ "$found" -eq 0 ] && curl -fsSI -m 15 --retry 2 "https://cdn.shushu.cyou/files/$name" >/dev/null 2>&1; then
    found=1
  fi
  if [ "$found" -eq 0 ]; then
    log "ERROR: current package missing: $name (local and cdn); abort"
    exit 1
  fi
done

log "keep: ${KEEP[*]}"

delete_old() {
  local dir="$1"
  shift
  local pattern file base keep
  shopt -s nullglob
  for pattern in "$@"; do
    for file in "$dir"/$pattern; do
      [ -f "$file" ] || continue
      base="$(basename "$file")"
      keep=0
      for name in "${KEEP[@]}"; do
        [ "$base" = "$name" ] && keep=1
      done
      [ "$keep" -eq 1 ] && continue
      if [ "$DRY_RUN" = "1" ]; then
        log "DRY delete $file"
      else
        log "delete $file"
        rm -f -- "$file"
      fi
    done
  done
  shopt -u nullglob
}

delete_old "$PUB" 'shushu-yanxi*.apk' 'shushu-yanxi-win*.zip' 'shushu-ops*.apk'
delete_old "$DL"  'shushu-yanxi*.apk' 'shushu-yanxi-win*.zip' 'shushu-ops*.apk'

# 清掉下载中断留下的临时文件
find "$PUB" "$DL" -maxdepth 1 -type f \( -name '*.part' -o -name '*.tmp' -o -name '*.download' \) -mtime +1 -delete 2>/dev/null || true

# 只清理 Android 构建目录里超过 7 天的中间 APK；保留 out/shushu-yanxi.apk
find /opt/android-build/out -maxdepth 1 -type f \( -name 'aligned.apk' -o -name 'base.apk' \) -mtime +7 -delete 2>/dev/null || true

# 只清理 /tmp 里超过 7 天的旧安装包
find /tmp -maxdepth 1 -type f \( -name 'shushu-*.apk' -o -name 'shushu-*.zip' \) -mtime +7 -delete 2>/dev/null || true

log "done; disk: $(df -h / | awk 'NR==2{print $4" free ("$5" used)"}')"
