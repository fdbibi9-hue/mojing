#!/usr/bin/env python3
"""数据节点每日清理临时文件与旧日志。"""
import os, time
from datetime import datetime
LOG="/var/log/shushu-data-cleanup.log"
def log(m):
    now=datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line=f"[{now}] {m}"
    print(line); open(LOG,"a").write(line+"\n")
def old(p,d):
    try: return time.time()-os.path.getmtime(p)>d*86400
    except OSError: return False
def clean(root,days,suffixes=(),prefixes=()):
    n=0
    for dp,dns,fns in os.walk(root):
        dns[:]=[d for d in dns if d not in ("node_modules",".git")]
        for f in fns:
            if suffixes and not any(f.endswith(s) for s in suffixes): continue
            if prefixes and not any(f.startswith(p) for p in prefixes): continue
            p=os.path.join(dp,f)
            if old(p,days):
                try: os.remove(p); n+=1
                except OSError: pass
    return n
n=clean("/tmp",7)
n+=clean("/opt/shushu-data/logs",14,suffixes=(".log.",".gz",".tmp"))
for f in ("/opt/shushu-data/status.json.tmp","/opt/shushu-data/.status.lock"):
    try:
        if old(f,1): os.remove(f); n+=1
    except OSError: pass
log(f"data node cleaned {n} items")
