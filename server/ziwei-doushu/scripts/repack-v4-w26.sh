#!/bin/bash
# v4.0 原始数据重压缩：zstd --long=27 → --long=26
#
# 原因：fzstd 在部分浏览器/WebView 中解码 128 MB 窗口（--long=27）会静默产生
# 错误字节；64 MB 窗口（--long=26）验证通过，解压内容 SHA256 与原文件一致。
# 压缩率略降（77 年约 155 MB → 约 250 MB），换取客户端离线解压可靠。
set -euo pipefail

SRC="${1:-/opt/ziwei/data/v4.0/raw}"
DST="${2:-/opt/ziwei/data/v4.0/repack}"
JOBS="${JOBS:-2}"

mkdir -p "$DST"
export SRC DST
ls "$SRC"/year-*.zst | xargs -P "$JOBS" -I{} bash -c '
  f="{}"; b=$(basename "$f");
  tmp="$DST/.$b.tmp";
  zstd -dc --long=27 "$f" 2>/dev/null | zstd -15 --long=26 -q -f -o "$tmp"
  mv "$tmp" "$DST/$b"
  echo "repacked $b $(stat -c%s "$DST/$b") bytes"
'
echo "done: $DST"
