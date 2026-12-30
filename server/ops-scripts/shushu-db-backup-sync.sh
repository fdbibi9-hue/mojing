#!/bin/bash
set -euo pipefail
STAMP=$(date +%F_%H%M)
OUT="/opt/shushu-db-backups/$STAMP"
DATA_KEY="/root/.ssh/id_ed25519_data_node"
DATA_HOST="root@10.0.0.20"
SSH_OPTS="-i $DATA_KEY -o StrictHostKeyChecking=accept-new -o BatchMode=yes"

mkdir -p "$OUT"
TMP=$(mktemp /tmp/shushu-auth-XXXX.dump)
ssh $SSH_OPTS "$DATA_HOST" "docker exec shushu-pg pg_dump -U shushu_auth -Fc -d shushu_auth" > "$TMP"
mv "$TMP" "$OUT/shushu_auth.dump"

# Dump MySQL from data node shushu-mysql (migrated off local faka-mysql)
if docker inspect faka-mysql >/dev/null 2>&1; then
  docker exec faka-mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --single-transaction --routines --triggers --events --set-gtid-purged=OFF --databases acg_faka mpay_v1' | gzip -6 > "$OUT/faka.sql.gz"
else
  ssh $SSH_OPTS "$DATA_HOST" 'bash -s' <<'REMOTE_DUMP' | gzip -6 > "$OUT/faka.sql.gz"
docker exec shushu-mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --single-transaction --routines --triggers --events --set-gtid-purged=OFF --databases acg_faka mpay_v1'
REMOTE_DUMP
fi

chmod 600 "$OUT"/*
rsync -a --delete -e "ssh $SSH_OPTS" "$OUT" "$DATA_HOST:/opt/shushu-db-backups/"
ssh $SSH_OPTS "$DATA_HOST" "find /opt/shushu-db-backups -mindepth 1 -maxdepth 1 -type d -mtime +6 -exec rm -rf {} +"
find /opt/shushu-db-backups -mindepth 1 -maxdepth 1 -type d -mtime +6 -exec rm -rf {} +
echo "db backup synced: $STAMP"
