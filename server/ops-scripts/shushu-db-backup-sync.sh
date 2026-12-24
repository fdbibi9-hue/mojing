#!/bin/bash
set -euo pipefail
STAMP=$(date +%F_%H%M)
OUT="/opt/shushu-db-backups/$STAMP"
mkdir -p "$OUT"
TMP=$(mktemp /tmp/shushu-auth-XXXX.dump)
runuser -u postgres -- pg_dump -Fc -d shushu_auth > "$TMP"
mv "$TMP" "$OUT/shushu_auth.dump"
PW=$(python3 - <<'PY'
import subprocess, json
ins = json.loads(subprocess.check_output(["docker", "inspect", "faka-mysql"]))[0]
print([x.split("=", 1)[1] for x in ins["Config"]["Env"] if x.startswith("MYSQL_ROOT_PASSWORD=")][0])
PY
)
docker exec -e MYSQL_PWD="$PW" faka-mysql mysqldump -uroot \
  --single-transaction --routines --triggers --events --set-gtid-purged=OFF \
  --databases acg_faka mpay_v1 | gzip -6 > "$OUT/faka.sql.gz"
chmod 600 "$OUT"/*
rsync -a --delete -e "ssh -i /root/.ssh/id_ed25519_data_node -o StrictHostKeyChecking=no -o BatchMode=yes" \
  "$OUT" root@10.0.0.20:/opt/shushu-db-backups/
ssh -i /root/.ssh/id_ed25519_data_node -o StrictHostKeyChecking=no -o BatchMode=yes \
  root@10.0.0.20 "find /opt/shushu-db-backups -mindepth 1 -maxdepth 1 -type d -mtime +6 -exec rm -rf {} +"
find /opt/shushu-db-backups -mindepth 1 -maxdepth 1 -type d -mtime +6 -exec rm -rf {} +
echo "db backup synced: $STAMP"
