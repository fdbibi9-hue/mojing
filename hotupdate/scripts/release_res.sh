#!/usr/bin/env bash
# Release a new resource version (run on the dev machine).
#
#   scripts/release_res.sh <res_src_dir> <version> [rollout_percent] ["zh-CN=更新说明"]
#
# Steps: pack (full + diffs + manifest) -> self verify -> upload packages ->
# upload manifest LAST (so clients never see a manifest pointing to missing files).
#
# Configure via env (no secrets in this file):
#   MOJING_PUBLISH_DIR  local publish dir kept between releases (default: ./publish)
#   MOJING_BASE_URL     public URL of the publish dir (default: https://your-server.example/res/v2)
#   MOJING_SSH          ssh alias of the server (default: your-server -> ~/.ssh/config)
#   MOJING_REMOTE_DIR   remote dir (default: /var/www/mojing/public/res/v2)
#   MOJING_MIN_APP      lowest compatible app version (default: 1.7.10)
set -euo pipefail

SRC="${1:?res src dir}"
VERSION="${2:?version, e.g. 2026.12.18.1}"
ROLLOUT="${3:-10}"
NOTE="${4:-zh-CN=资源内容更新}"

HERE="$(cd "$(dirname "$0")" && pwd)"
CLI="${MOJING_CLI:-$HERE/../rust/target/release/mojing-res}"
PUB="${MOJING_PUBLISH_DIR:-./publish}"
BASE="${MOJING_BASE_URL:-https://your-server.example/res/v2}"
SSH="${MOJING_SSH:-your-server}"
REMOTE="${MOJING_REMOTE_DIR:-/var/www/mojing/public/res/v2}"
MIN_APP="${MOJING_MIN_APP:-1.7.10}"

"$CLI" pack --src "$SRC" --version "$VERSION" --out "$PUB" --base-url "$BASE" \
  --min-app "$MIN_APP" --rollout "$ROLLOUT" --note "$NOTE"
"$CLI" verify --out "$PUB" --latest 1

ssh "$SSH" "mkdir -p '$REMOTE/packages' '$REMOTE/history'"
# 1) immutable packages first
rsync -av --ignore-existing "$PUB/packages/" "$SSH:$REMOTE/packages/"
# 2) back up the live manifest, then publish the new one atomically
ssh "$SSH" "[ -f '$REMOTE/manifest.json' ] && cp '$REMOTE/manifest.json' '$REMOTE/history/manifest-before-$VERSION.json' || true"
rsync -av "$PUB/manifest.json" "$SSH:$REMOTE/manifest.json.new"
ssh "$SSH" "mv '$REMOTE/manifest.json.new' '$REMOTE/manifest.json'"

echo "Published $VERSION at ${ROLLOUT}% rollout."
echo "Verify: curl -fsS $BASE/manifest.json | head -c 400"
echo "Ramp up: $CLI rollout --out $PUB --version $VERSION --percent 50 && re-upload manifest"
