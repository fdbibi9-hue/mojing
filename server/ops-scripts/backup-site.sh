#!/bin/bash
# weekly snapshot of site source + ops panel into /opt/ziwei/backup (keep last 4 each；源码快照不包含安装包与 v4 数据)
set -u
B=/opt/ziwei/backup
mkdir -p "$B"
chmod 700 "$B" 2>/dev/null || true
TS=$(date +%Y%m%d-%H%M)
tar -czf "$B/site-src-$TS.tar.gz" \
  -C /opt/ziwei/ziwei-doushu \
  --exclude=node_modules --exclude=.next --exclude=.git --exclude=tsconfig.tsbuildinfo \
  --exclude=public/*.apk --exclude=public/*.zip --exclude=public/v4-data --exclude=public/music \
  . 2>/dev/null
tar -czf "$B/ops-panel-$TS.tar.gz" -C /opt/ziwei-ops server.js dashboard.html config.json 2>/dev/null
chmod 600 "$B"/site-src-$TS.tar.gz "$B"/ops-panel-$TS.tar.gz 2>/dev/null || true
for pat in 'site-src-' 'ops-panel-'; do
  ls -1t "$B"/"$pat"*.tar.gz 2>/dev/null | tail -n +8 | xargs -r rm -f
done
echo "$(date '+%F %T') backup ok ts=$TS" >> "$B/backup.log"
ls -1 "$B" | tail -12
echo '=== BACKUP_DONE ==='
