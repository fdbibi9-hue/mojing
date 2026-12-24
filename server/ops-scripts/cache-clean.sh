#!/bin/bash
# prune v4 decompressed cache: keep newest KEEP year files (default 10), delete older
# usage: cache-clean.sh [KEEP]
D=/opt/ziwei/data/v4.0/cache
KEEP=${1:-10}
mkdir -p "$D"
mapfile -t files < <(ls -1t "$D"/year-*.jsonl 2>/dev/null)
total=${#files[@]}
if [ "$total" -le "$KEEP" ]; then
  echo "$(date '+%F %T') cache=$total keep=$KEEP nothing-to-prune"
  exit 0
fi
n=0
for f in "${files[@]:$KEEP}"; do
  rm -f "$f"
  n=$((n+1))
  echo "$(date '+%F %T') pruned $(basename "$f")"
done
echo "$(date '+%F %T') cache=$total keep=$KEEP pruned=$n"
