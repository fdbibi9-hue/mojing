#!/usr/bin/env python3
"""服务器 -> 内网数据节点 10.0.0.20：每 3 天同步代码与资料快照。"""
import os, subprocess, sys, time
from datetime import datetime

NODE = "root@10.0.0.20"
KEY = "/root/.ssh/id_ed25519_data_node"
BASE = "/opt/shushu-data"
LOG = "/var/log/ziwei-data-node-backup.log"
SSH = f"ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -i {KEY}"


def log(msg):
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    line = f"[{datetime.now().strftime('%Y-%m-%d %H:%M:%S')}] {msg}"
    print(line)
    with open(LOG, "a") as f:
        f.write(line + "\n")


def run(cmd, timeout=1800):
    p = subprocess.run(cmd, text=True, capture_output=True, timeout=timeout)
    if p.returncode != 0:
        log("FAIL " + " ".join(cmd[:6]) + "\n" + (p.stderr or "")[-800:])
        raise RuntimeError((p.stderr or "")[-1200:])
    return p


def rsync(src, dst, delete=False):
    cmd = ["rsync", "-a"]
    if delete:
        cmd.append("--delete")
    cmd += ["-e", SSH, src.rstrip("/") + "/", f"{NODE}:{dst.rstrip('/')}/"]
    run(cmd)


def main():
    started = time.time()
    stamp = datetime.now().strftime("%Y%m%d-%H%M")
    # 资料主副本
    rsync("/opt/ziwei-data/v4", f"{BASE}/v4")
    rsync("/opt/ziwei-data/datasets", f"{BASE}/datasets")
    rsync("/opt/ziwei-data/sources", f"{BASE}/sources")
    rsync("/opt/ziwei-data/knowledge", f"{BASE}/knowledge")
    # 公开安装包 / 下载页
    rsync("/opt/ziwei/ziwei-doushu/public/download", f"{BASE}/downloads", delete=True)
    # 代码快照（不包含依赖、构建产物、密钥、资料）
    tar = f"/tmp/ziwei-code-{stamp}.tar.gz"
    src_dirs = [d for d in ("ziwei/ziwei-doushu", "ziwei-ops", "shushu-auth", "shushu-mail-relay")
                if os.path.isdir(os.path.join("/opt", d))]
    if not src_dirs:
        raise RuntimeError("no source directories to archive")
    run(["tar", "-czf", tar,
         "--exclude=node_modules", "--exclude=.next", "--exclude=.next.bak-*",
         "--exclude=.git", "--exclude=.env", "--exclude=.env.*",
         "--exclude=*.pem", "--exclude=*.key", "--exclude=*.log",
         "--exclude=public/download", "--exclude=public/datasets",
         "-C", "/opt", *src_dirs])
    run(["scp", "-q", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
         "-i", KEY, tar, f"{NODE}:{BASE}/backups/"])
    # 远端只保留最近 10 份代码包
    run(["ssh", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
         "-i", KEY, NODE,
         f"cd {BASE}/backups && ls -1t ziwei-code-*.tar.gz 2>/dev/null | tail -n +11 | xargs -r rm -f"])
    try:
        os.remove(tar)
    except OSError:
        pass
    log(f"synced in {int(time.time()-started)}s; code={os.path.basename(tar)}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:
        log("backup failed: " + repr(e))
        sys.exit(1)
