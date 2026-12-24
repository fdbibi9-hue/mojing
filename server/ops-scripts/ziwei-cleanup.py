#!/usr/bin/env python3
"""每日清理服务器垃圾 / 临时文件。

只清理明确的临时文件、旧日志、旧 .bak、旧构建备份；
不碰术数资料、数据库、安装包、站点快照。
"""
import os
import shutil
import time
from datetime import datetime

LOG = "/var/log/ziwei-cleanup.log"


def log(msg):
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    line = f"[{datetime.now().strftime('%Y-%m-%d %H:%M:%S')}] {msg}"
    print(line)
    with open(LOG, "a") as f:
        f.write(line + "\n")


def old(path, days):
    try:
        return time.time() - os.path.getmtime(path) > days * 86400
    except OSError:
        return False


def clean_files(root, days, suffixes=(), prefixes=(), skip_env=True):
    removed = 0
    if not os.path.exists(root):
        return 0
    for dp, dns, fns in os.walk(root):
        dns[:] = [d for d in dns if d not in ("node_modules", ".next", ".git")]
        for fn in fns:
            if skip_env and fn.startswith(".env"):
                continue
            if suffixes and not any(fn.endswith(s) for s in suffixes):
                continue
            if prefixes and not any(fn.startswith(p) for p in prefixes):
                continue
            fp = os.path.join(dp, fn)
            if old(fp, days):
                try:
                    os.remove(fp)
                    removed += 1
                except OSError:
                    pass
    return removed


def clean_dirs(root, days, names=(), prefixes=()):
    removed = 0
    if not os.path.exists(root):
        return 0
    for dp, dns, _ in os.walk(root, topdown=False):
        for d in list(dns):
            if d in names or any(d.startswith(p) for p in prefixes):
                fp = os.path.join(dp, d)
                if old(fp, days):
                    shutil.rmtree(fp, ignore_errors=True)
                    removed += 1
    return removed


def clean_server():
    total = 0
    total += clean_files("/tmp", 7)
    total += clean_files("/opt/ziwei/ziwei-doushu", 14, (".bak-", ".bak."))
    total += clean_files("/opt/ziwei-ops", 7, (".bak-", ".bak."))
    total += clean_files("/opt/shushu-mail-relay", 7, (".bak-", ".bak."))
    total += clean_files("/opt/shushu-auth", 7, (".bak-", ".bak."))
    total += clean_dirs("/opt/ziwei/ziwei-doushu", 14, prefixes=(".next.bak-",))
    total += clean_files("/opt/ziwei", 14, (".log",))
    total += clean_files("/opt/android-build", 14, (".log",))
    total += clean_files("/opt/win-build", 14, (".log",))
    log(f"server cleaned {total} items")
    return total


if __name__ == "__main__":
    try:
        clean_server()
    except Exception as e:
        log("cleanup failed: " + repr(e))
        raise
