#!/usr/bin/env bash
# 将 next build 产物整理成 Android / Windows 壳可直接加载的离线静态站。
# 说明：页面本身是客户端组件，排盘算法在浏览器执行；AI / 账户接口在运行时
# 通过 layout.tsx 的 offline 补丁转发到 118.31.4.13。
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-offline-web}"
# 必须绝对化：脚本内有多处 cd 子 shell，相对路径会让产物写到 .next 里去。
case "$OUT" in
  /*) ;;
  *) OUT="$(pwd)/$OUT" ;;
esac
NEXT_DIR=".next"

if [ ! -d "$NEXT_DIR/server/app" ]; then
  echo "缺少 $NEXT_DIR/server/app，请先运行 npm run build" >&2
  exit 1
fi

rm -rf "$OUT"
mkdir -p "$OUT/_next" "$OUT/_next/static"

# 静态 JS/CSS/字体
cp -a "$NEXT_DIR/static/." "$OUT/_next/static/"

# public 下的图标、manifest、更新清单等
if [ -d public ]; then
  rsync -a --exclude="*.apk" --exclude="*.zip" --exclude="*.exe" --exclude="download" \
  --exclude="web/" --exclude="offline-web-*/" --exclude="v4-data/" \
  public/ "$OUT/"
fi

# 把 .next/server/app 下的 HTML 复制成静态路径：
#   index.html          -> index.html
#   heming.html         -> heming/index.html
#   foo/bar.html        -> foo/bar/index.html
(
  cd "$NEXT_DIR/server/app"
  find . -type f -name '*.html' -print0 | while IFS= read -r -d '' f; do
    rel="${f#./}"
    if [ "$rel" = "index.html" ]; then
      dest="index.html"
    else
      dest="${rel%.html}/index.html"
    fi
    mkdir -p "$OUT/$(dirname "$dest")"
    cp "$f" "$OUT/$dest"
  done
)

# RSC/segments 一并带上，避免客户端路由预取 404（不是必需，但更接近在线体验）
(
  cd "$NEXT_DIR/server/app"
  find . -type f \( -name '*.rsc' -o -name '*.segments' \) -print0 | while IFS= read -r -d '' f; do
    rel="${f#./}"
    mkdir -p "$OUT/$(dirname "$rel")"
    cp "$f" "$OUT/$rel"
  done
)

# service worker 与更新清单必须在根路径
[ -f public/sw.js ] && cp public/sw.js "$OUT/sw.js" || true

echo "离线站已生成：$OUT"
echo "页面数：$(find "$OUT" -name 'index.html' | wc -l)"
du -sh "$OUT"
