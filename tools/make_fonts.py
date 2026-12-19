#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从上游开源字体生成 App 用的 TTF 子集。

上游（与网页版 `public/fonts` 同源，许可证就放在 assets/legal/）：
  - Noto Sans SC（思源黑体）    https://github.com/notofonts/noto-cjk   Sans2.004
  - LXGW WenKai（霞鹜文楷）     https://github.com/lxgw/LxgwWenKai      v1.530
  - JetBrains Mono             https://github.com/JetBrains/JetBrainsMono v2.304

两步：
  1. 子集到 GB2312 全集 + ASCII + 常用标点（7,561 字），把 24.7MB 压到 3.5MB；
  2. **改名**。OFL 1.1 的保留字体名条款：霞鹜文楷保留 '霞鹜'/'LXGW'，
     子集属于修改版本，不得继续使用保留名。故内部族名统一改成 ZW*。

用法：
    pip install fonttools brotli
    python tools/make_fonts.py <上游字体目录> <输出目录>
"""
from __future__ import annotations

import os
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

# 上游文件 → 输出文件 → 族名/字重
JOBS = [
    ("LXGWWenKai-Regular.ttf", "ZWWenKai-Regular.ttf", "ZWWenKai", "Regular"),
    ("LXGWWenKai-Medium.ttf", "ZWWenKai-Medium.ttf", "ZWWenKai", "Medium"),
    ("NotoSansSC-Regular.otf", "ZWSansSC-Regular.ttf", "ZWSansSC", "Regular"),
    ("NotoSansSC-Medium.otf", "ZWSansSC-Medium.ttf", "ZWSansSC", "Medium"),
    ("JetBrainsMono-Regular.ttf", "ZWMono.ttf", "ZWMono", "Regular"),
]

EXTRA = (
    "　、。〃々〈〉《》「」『』【】〔〕〖〗〝〞–—‘’‛“”„‟…‧﹏·×÷±°′″℃"
    "￥$€£¥‰§¶©®™←↑→↓↔⇄★☆○●◎◇◆□■△▲▽▼※"
    "墨荆术数紫微斗八字吠陀占星六爻梅花奇门遁甲大壬太乙金口诀玄空八宅"
    "黄历择日姓名五格塔罗雷诺曼灵签解梦相面相手倪海厦古籍原典知识库"
    "积分账户内购模型解读排盘命宫身主五行局四化禄权科忌庙旺利平不陷闲地"
)


def charset(path: str) -> int:
    chars: set[str] = set()
    for b1 in range(0xA1, 0xAA):
        for b2 in range(0xA1, 0xFF):
            try:
                chars.add(bytes([b1, b2]).decode("gb2312"))
            except Exception:
                pass
    for b1 in range(0xB0, 0xF8):
        for b2 in range(0xA1, 0xFF):
            try:
                chars.add(bytes([b1, b2]).decode("gb2312"))
            except Exception:
                pass
    chars |= {chr(c) for c in range(0x20, 0x7F)}
    chars |= set(EXTRA)
    text = "".join(sorted(chars))
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    return len(text)


def rename(path: str, family: str, subfamily: str) -> None:
    font = TTFont(path)
    table = font["name"]
    table.names = []
    postscript = f"{family}-{subfamily}".replace(" ", "")
    for pid, eid, lid in ((3, 1, 0x409), (1, 0, 0)):
        table.setName(family, 1, pid, eid, lid)
        table.setName(subfamily, 2, pid, eid, lid)
        table.setName(f"{family} {subfamily}", 4, pid, eid, lid)
        table.setName(postscript, 6, pid, eid, lid)
        table.setName(family, 16, pid, eid, lid)
        table.setName(subfamily, 17, pid, eid, lid)
    font.save(path)


def build(src_dir: str, out_dir: str) -> None:
    chars_file = os.path.join(out_dir, "_charset.txt")
    count = charset(chars_file)
    print(f"字符集：{count} 字")

    for src, dst, family, subfamily in JOBS:
        src_path = os.path.join(src_dir, src)
        if not os.path.exists(src_path):
            print(f"跳过（缺源文件）：{src}")
            continue
        dst_path = os.path.join(out_dir, dst)
        subset.main([
            src_path,
            f"--text-file={chars_file}",
            f"--output-file={dst_path}",
            "--layout-features=*",
            "--name-IDs=*",
            "--glyph-names",
            "--symbol-cmap",
            "--legacy-cmap",
            "--notdef-glyph",
            "--notdef-outline",
            "--recommended-glyphs",
        ])
        rename(dst_path, family, subfamily)
        size = os.path.getsize(dst_path) / 1048576
        print(f"  {dst}: {size:.2f} MB")

    os.remove(chars_file)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    build(sys.argv[1], sys.argv[2])
