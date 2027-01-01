#!/usr/bin/env python3
"""墨荆高风险 IP 通报库同步工具。

默认拉取：
  https://raw.githubusercontent.com/fdbibi9-hue/mojing/main/security/high-risk-ips.json
也可以读取本地 JSON 文件。

用法示例：
  python3 high-risk-ip-sync.py --format plain
  python3 high-risk-ip-sync.py --format nginx --output /etc/nginx/conf.d/high-risk-ips.conf
  python3 high-risk-ip-sync.py --format nginx --output /etc/nginx/conf.d/high-risk-ips.conf --apply-nginx
  python3 high-risk-ip-sync.py --format ufw
  sudo python3 high-risk-ip-sync.py --format ufw --apply-ufw
"""
import argparse
import ipaddress
import json
import subprocess
import sys
import urllib.request
from datetime import datetime

RAW_URL = "https://raw.githubusercontent.com/fdbibi9-hue/mojing/main/security/high-risk-ips.json"
API_URL = "https://shushu.cyou/__mojing_sec/public/high-risk-ips.json"


def load_registry(source):
    if source.startswith(("http://", "https://")):
        req = urllib.request.Request(source, headers={"User-Agent": "high-risk-ip-sync/1.0"})
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.loads(r.read().decode("utf-8"))
    with open(source, encoding="utf-8") as f:
        return json.load(f)


def valid_ips(reg, only_verified=False):
    out = []
    seen = set()
    for item in reg.get("ips") or []:
        ip = str(item.get("ip", "")).strip()
        try:
            ipaddress.ip_address(ip)
        except ValueError:
            continue
        if ip in seen:
            continue
        if only_verified and item.get("status") != "verified_high_risk":
            continue
        seen.add(ip)
        out.append(item)
    return out


def main():
    ap = argparse.ArgumentParser(description="同步墨荆高风险 IP 通报库")
    ap.add_argument("--source", default=RAW_URL, help="JSON URL 或本地文件路径")
    ap.add_argument("--format", choices=["plain", "nginx", "ufw", "json"], default="plain")
    ap.add_argument("--only-verified", action="store_true", help="只输出 48h 未复核而升级的高风险 IP")
    ap.add_argument("--output", help="输出到文件（默认 stdout）")
    ap.add_argument("--apply-nginx", action="store_true", help="写入 Nginx 配置后执行 nginx -t && nginx -s reload")
    ap.add_argument("--apply-ufw", action="store_true", help="逐条执行 ufw deny from <ip>（需要 root）")
    args = ap.parse_args()

    reg = load_registry(args.source)
    items = valid_ips(reg, args.only_verified)
    now = datetime.now().astimezone().isoformat(timespec="seconds")

    if args.format == "json":
        text = json.dumps({"updated_at": reg.get("updated_at"), "count": len(items), "ips": items}, ensure_ascii=False, indent=2) + "\n"
    elif args.format == "plain":
        text = "\n".join(x["ip"] for x in items) + ("\n" if items else "")
    elif args.format == "nginx":
        lines = [f"# 墨荆高风险 IP 通报库 · synced {now} · {len(items)} IPs", "# 在 http 或 server 块 include 本文件；不包含私钥或任何内部信息"]
        for x in items:
            ip = x["ip"]
            suffix = "6" if ":" in ip else "4"
            # 使用 deny 指令（兼容 IPv4 / IPv6）
            lines.append(f"deny {ip};")
        text = "\n".join(lines) + "\n"
    elif args.format == "ufw":
        lines = [f"# 墨荆高风险 IP 通报库 · synced {now} · {len(items)} IPs"]
        for x in items:
            ip = x["ip"]
            lines.append(f"ufw deny from {ip} comment 'mojing-high-risk-ip'")
        text = "\n".join(lines) + "\n"
    else:
        raise SystemExit("unknown format")

    if args.format == "ufw" and args.apply_ufw:
        for x in items:
            ip = x["ip"]
            p = subprocess.run(["ufw", "deny", "from", ip, "comment", "mojing-high-risk-ip"], text=True, capture_output=True)
            if p.returncode != 0:
                print(f"failed {ip}: {(p.stderr or p.stdout).strip()[:200]}", file=sys.stderr)
        print(f"已向 UFW 写入 {len(items)} 条高风险 IP 规则")
        return

    if args.output:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(text)
        print(f"写入 {args.output}（{len(items)} IPs）")
        if args.format == "nginx" and args.apply_nginx:
            subprocess.run(["nginx", "-t"], check=True)
            subprocess.run(["nginx", "-s", "reload"], check=True)
            print("Nginx 已重载")
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main()
