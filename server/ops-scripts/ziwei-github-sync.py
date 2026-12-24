#!/usr/bin/env python3
"""服务器快照推送到 GitHub。

用法:
  ziwei-github-sync.py server   # 服务器代码+配置 -> mojing-private main 分支

- 只提交源码、配置和可公开资料；.env、私钥、安装包、v4 raw 不入库。
- 术数资料主副本在内网数据节点，不再走 VPS。
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from datetime import datetime

ROOT = "/opt/ziwei"
PROJECT = os.path.join(ROOT, "ziwei-doushu")
WORK_ROOT = os.path.join(ROOT, "backup", "github-sync")
LOG = "/var/log/ziwei-github-sync.log"
GH_ENV = "/etc/ziwei-github.env"

RSYNC_EXCLUDES = [
    "node_modules/", ".next/", ".next.bak-*/", ".git/",
    "public/download/", "public/datasets/", "public/v4-data/raw/",
    ".env", ".env.*", ".env.local", ".env.local.*", "*.pem", "*.key", "*.log",
    "*.bak-*", "__pycache__/", "*.pyc", ".DS_Store",
    "_buildlogs/", "public/web/",
    "backup-20261209-*/", "dashboard.before-v7.html", "backup-dashboard-*.html",
]


def log(msg):
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    line = f"[{datetime.now().strftime('%Y-%m-%d %H:%M:%S')}] {msg}"
    print(line)
    with open(LOG, "a") as f:
        f.write(line + "\n")


def load_env(path):
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path):
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        out[k.strip()] = v.strip()
    return out


def run(cmd, cwd=None, check=True, quiet=False, env=None):
    p = subprocess.run(cmd, cwd=cwd, text=True, capture_output=True, env=env)
    if p.returncode != 0 and check:
        if not quiet:
            log(f"命令失败: {' '.join(cmd[:4])} ...\n{p.stderr[-800:]}")
        raise RuntimeError(p.stderr[-1200:])
    return p


def rsync(src, dst, extra=None):
    os.makedirs(dst, exist_ok=True)
    cmd = ["rsync", "-a", "--delete"]
    for x in RSYNC_EXCLUDES:
        cmd += ["--exclude", x]
    if extra:
        for x in extra:
            cmd += ["--exclude", x]
    cmd += [src.rstrip("/") + "/", dst.rstrip("/") + "/"]
    run(cmd)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def manifest(root, label, note=""):
    files = []
    for dp, dns, fns in os.walk(root):
        dns[:] = [d for d in dns if d not in (".git", "node_modules", ".next")]
        for fn in sorted(fns):
            fp = os.path.join(dp, fn)
            rel = os.path.relpath(fp, root).replace(os.sep, "/")
            files.append({"path": rel, "size": os.path.getsize(fp), "sha256": sha256(fp)})
    return {
        "label": label,
        "source": "server",
        "generated_at": datetime.now().astimezone().isoformat(timespec="seconds"),
        "note": note,
        "files": files,
        "total_files": len(files),
        "total_bytes": sum(x["size"] for x in files),
    }


def git_repo(path, branch):
    os.makedirs(path, exist_ok=True)
    fresh = not os.path.isdir(os.path.join(path, ".git"))
    if fresh:
        run(["git", "init", "-b", branch], cwd=path)
        run(["git", "config", "user.name", "Ziwei Backup"], cwd=path)
        run(["git", "config", "user.email", "backup@local"], cwd=path)
        run(["git", "remote", "add", "origin", "https://github.com/YOUR_ORG/YOUR_PRIVATE_REPO.git"], cwd=path)
    else:
        run(["git", "checkout", "-B", branch], cwd=path, check=False)
    return path


def commit_push(repo, branch, token, message):
    run(["git", "add", "-A"], cwd=repo)
    p = run(["git", "diff", "--cached", "--quiet"], cwd=repo, check=False)
    if p.returncode == 0:
        log(f"{branch}: 无变化，跳过")
        return False
    run(["git", "commit", "-m", message], cwd=repo)
    genv = os.environ.copy()
    genv["GIT_ASKPASS"] = "/usr/local/sbin/ziwei-git-askpass.sh"
    genv["GIT_TERMINAL_PROMPT"] = "0"
    genv["GIT_HTTP_LOW_SPEED_LIMIT"] = "1000"
    genv["GIT_HTTP_LOW_SPEED_TIME"] = "30"
    # 服务器直连 GitHub 443 会被阻断；统一走本机 mihomo 代理。
    genv.setdefault("https_proxy", "http://127.0.0.1:7890")
    genv.setdefault("http_proxy", "http://127.0.0.1:7890")
    p = run(["git", "push", "origin", f"HEAD:{branch}"], cwd=repo, check=False, quiet=True, env=genv)
    if p.returncode != 0:
        # 首次推送遇到远端已有分支时，先对齐远端再推。
        log(f"{branch}: 推送未成功，尝试对齐远端")
        fetch = run(["git", "fetch", "origin", branch], cwd=repo, check=False, quiet=True, env=genv)
        if fetch.returncode == 0:
            run(["git", "reset", "--soft", "FETCH_HEAD"], cwd=repo)
            run(["git", "commit", "-m", message], cwd=repo)
            p = run(["git", "push", "origin", f"HEAD:{branch}"], cwd=repo, check=False, quiet=True, env=genv)
    if p.returncode != 0:
        raise RuntimeError(p.stderr[-1200:])
    log(f"{branch}: 已推送 {p.stdout.strip()[:200]}")
    return True


def build_data_tree(data):
    os.makedirs(data, exist_ok=True)
    shutil.copytree(os.path.join(PROJECT, "public/datasets/shushu"),
                    os.path.join(data, "datasets/shushu"), dirs_exist_ok=True)
    shutil.copytree(os.path.join(PROJECT, "lib/classics/data"),
                    os.path.join(data, "classics"), dirs_exist_ok=True)
    shutil.copytree(os.path.join(PROJECT, "lib/nihai"),
                    os.path.join(data, "nihai"), dirs_exist_ok=True)
    ling = os.path.join(data, "lingqian")
    os.makedirs(ling, exist_ok=True)
    for f in os.listdir(os.path.join(PROJECT, "lib/shushu")):
        if f.startswith("lingqian") and f.endswith(".ts"):
            shutil.copy2(os.path.join(PROJECT, "lib/shushu", f), os.path.join(ling, f))
    taiyi = os.path.join(data, "taiyi")
    os.makedirs(taiyi, exist_ok=True)
    p = os.path.join(PROJECT, "lib/shushu/taiyi-data.json")
    if os.path.exists(p):
        shutil.copy2(p, os.path.join(taiyi, "taiyi-data.json"))
    zk = os.path.join(data, "ziwei-knowledge")
    os.makedirs(zk, exist_ok=True)
    for f in ("heming-knowledge.ts", "patterns.ts", "patterns-dingfu.ts",
              "patterns-dinggui.ts", "patterns-dingpin.ts", "patterns-dingza.ts",
              "school-data.ts", "school-tables.generated.ts", "famous.ts",
              "shier-shen.ts", "sihua.ts"):
        p = os.path.join(PROJECT, "lib/ziwei", f)
        if os.path.exists(p):
            shutil.copy2(p, os.path.join(zk, f))
    p = os.path.join(PROJECT, "lib/seo/knowledge.ts")
    if os.path.exists(p):
        shutil.copy2(p, os.path.join(zk, "seo-knowledge.ts"))


def _mask_env_text(text):
    out = []
    for ln in text.splitlines():
        s = ln.strip()
        if s and not s.startswith('#') and '=' in s:
            k, v = ln.split('=', 1)
            ks = k.strip()
            if any(w in ks.upper() for w in ('PASSWORD', 'PASS', 'SECRET', 'TOKEN', 'PRIVATE', 'API_KEY', 'APIKEY', '_KEY')):
                # 只保留变量名，值统一改为安全占位
                out.append(f"{k}=<FILL_VIA_ENV>")
                continue
        out.append(ln)
    return '\n'.join(out) + '\n'


def _scrub_compose(text):
    import re
    def repl(m):
        indent, key, sep = m.group(1), m.group(2), m.group(3)
        return f"{indent}{key}{sep}\"${{{key}}}\""
    return re.sub(
        r'(?m)^(\s*)([A-Z0-9_]*(?:PASSWORD|SECRET|TOKEN|PRIVATE_KEY|APP_KEY)[A-Z0-9_]*)(\s*:\s*)[^\n]+$',
        repl, text,
    )


def _copy_one(src, dst, mask_env=False, mode=0o644):
    if not os.path.isfile(src):
        return
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if mask_env:
        with open(src, encoding='utf-8', errors='replace') as f:
            txt = f.read()
        with open(dst, 'w', encoding='utf-8') as f:
            f.write(_mask_env_text(txt))
        os.chmod(dst, mode)
    else:
        shutil.copy2(src, dst)
        os.chmod(dst, mode)


SERVER_README_CONTENT = """# 服务器端全量代码与配置快照（mojing-private / server/）

> 本目录由主站 `/usr/local/sbin/ziwei-github-sync.py server` 每次快照时从生产服务器重建并推送（定时器 `ziwei-github-server.timer` 每 15 分钟兜底，文件监听 `ziwei-github-server-watch.service` 防抖 30 秒实时触发）。
> 因此**请勿只在本地 Git 仓库里往 `server/` 手工添加文件**——服务器源路径不存在的文件会在下一次快照被清理。需要常驻的新目录/文件，请先放到主站对应源目录或 `/opt/ziwei/server-code-mirror/`。

## 目录与生产路径对照表

| 子目录 | 生产服务器源路径 | 内容说明 |
|---|---|---|
| `ziwei-doushu/` | `/opt/ziwei/ziwei-doushu/` | 主站 Next.js 应用（App Router `app/`、组件 `components/`、业务与排盘 `lib/`、API 路由、`middleware.ts`、`scripts/`、`public/` 下 HTML/JS/CSS 静态页；不含 `node_modules`、`.next`、安装包 `public/download`、术数原始大数据 `public/datasets` / `public/v4-data`、备份文件） |
| `shushu-auth/` | `/opt/shushu-auth/` | 认证/账户/积分/邀请奖励后端（NestJS 编译产物 `dist/` **已完整入库**、`src/mail/mail-templates/` 邮件模板 `.hbs`、`patches-reg-2210/` 补丁归档与测试、`package.json`、`rewards-settings.json`、`docs/`、脱敏后的 `.env.example`）；生产入口 `node dist/main.js`，端口 `127.0.0.1:3100` |
| `ziwei-ops/` | `/opt/ziwei-ops/` | 运维面板 v2.6.3（`server.js`、`dashboard.html`、`lib/` 下 7 个只读监控模块、`security_baseline_ledger.json`、`smoke-test.py` 19 项冒烟、`ops-version.json`）；生产监听 `10.0.0.10:32190`（内网 IP） |
| `shushu-mail-relay/`（若生产存在） | `/opt/shushu-mail-relay/` | 邮件中继辅助代码 |
| `faka-stack/` | `/opt/faka-stack/` | 发卡与 MPAY 收银台栈：PHP 业务代码（`acg-faka/app`、`mpay/app`）、自定义覆盖挂载文件（Epay 插件、订单绑定、退款控制器、收银台视图、JS/CSS）、`Dockerfile`、`docker-*.conf`、**密码已替换为 `${VAR}` 占位**的 `docker-compose.yml` |
| `win-shell/` | `/opt/win-build/shushu-desktop` | 早期 Neutralino 桌面壳脚本（历史保留，当前 Windows 端为 Flutter 原生） |
| `ops-scripts/` | `/usr/local/sbin/` + `/opt/ziwei/backup/` | `ziwei-*`、`shushu-*` 运维脚本（不含 `.bak`），以及 systemd 启动必需的 `start-with-env.py`（环境变量包装器）、`backup-site.sh`、`cache-clean.sh` |
| `systemd-units/` | `/etc/systemd/system/` | 全部 `ziwei-*` 与 `shushu-*` 的 `.service`、`.timer` 以及 `*.service.d/` drop-in 配置（`ziwei.service`、`ziwei-ops.service`、`shushu-auth.service`、`shushu-db-tunnel.service`、各备份与清理定时器等） |
| `nginx-conf/` | `/www/server/panel/vhost/nginx/` + `/www/server/nginx/conf/` | 宝塔/nginx 站点 vhost 配置（`shushu.cyou.conf` 精确 4 包白名单与旧包 410、反代 3000/18082、`ip-direct.conf` 等）及主 `nginx.conf` |
| `cdn-node/` | 快快云 `/etc/nginx/sites-available/cdn.conf`（镜像于主站 `/opt/ziwei/cdn-node-config/cdn.conf`） | 自建 CDN 边缘节点 nginx 纯缓存配置（443 `X-Cache-Status`、缓存键忽略 query、80 不代理、仅放行静态路径） |
| `data-node/` | 内网数据节点 `/usr/local/sbin/shushu-data-*.py`、`/etc/systemd/system/shushu-data-*`（镜像于主站 `/opt/ziwei/server-code-mirror/data-node/`） | 数据节点的状态只读服务（`8088` `/status.json`）与清理服务脚本及 systemd unit |

## 安全与密钥边界（必读）

1. **绝不包含明文密钥文件**：`.env`、`.env.bak*`、`config.json`（运维面板）、`credentials.txt`、`mpay-private/`（支付渠道密钥）、`.cf_api_token`、`*.pem`、`*.key`、`*.jks` 全部被排除或拦截；脚本在推送前会做强制扫描，发现私钥块、`ghp_` token 或上述敏感文件名会**拒绝推送**。
2. 生产密钥的真实存放位置（均不在本目录）：
   - `shushu-auth`：服务器 `/opt/shushu-auth/.env`（root 600，由 systemd `EnvironmentFile=` 加载，通过 SSH 隧道 `shushu-db-tunnel.service` 访问数据节点 PostgreSQL `127.0.0.1:15432`）。
   - `ziwei` 与 `ziwei-ops`：AES-256-CBC 加密的 `/etc/ziwei/env.enc`（密钥 `/etc/ziwei/secret.key`），由 `/opt/ziwei/backup/start-with-env.py` 解密到 tmpfs `/run/ziwei-env` 与 `/run/ziwei-ops-env`（重启即清，明文不落盘）。**迁移机器时需重新生成 `/etc/ziwei/` 环境文件与密钥**。
   - 交接凭据全文：私有仓受控目录 `secrets/docs/`（仅私有仓保存，公开仓严禁出现）与数据节点 `/opt/shushu-data/docs/`。
3. 术数资料主副本按约定存放于内网数据节点，主站保留运行副本；`ziwei-data-node-backup.timer` 每 **3 天**（`OnUnitActiveSec=3d`）执行 `ziwei-data-node-backup.py` 做全量同步，`shushu-db-backup-sync.timer` 每天 **04:40** 同步数据库备份，`ziwei-backup.timer` 每天 **03:47** 做源码 tar 快照（本机保留最近 7 份）。
"""


def build_server(repo):
    server = os.path.join(repo, "server")
    shutil.rmtree(server, ignore_errors=True)
    shutil.rmtree(os.path.join(repo, "data"), ignore_errors=True)
    os.makedirs(server, exist_ok=True)

    # 1. Next.js 主站与 API
    rsync(PROJECT, os.path.join(server, "ziwei-doushu"),
          extra=["tmp-*", "*.tsbuildinfo", "dist.bak*"])
    _copy_one(os.path.join(PROJECT, ".env.example"), os.path.join(server, "ziwei-doushu", ".env.example"), mask_env=True)

    # 2. 运维面板（剔除 config.json 及其备份、运行期 data、旧 bak）
    rsync("/opt/ziwei-ops", os.path.join(server, "ziwei-ops"),
          extra=["/config.json", "/config.json.*", "/data/", "_tmp_test/", "*.bak*", "backup*/", "*.before-*"])
    _copy_one("/opt/ziwei-ops/ops-version.json", os.path.join(server, "ziwei-ops", "ops-version.json"))

    # 3. 认证服务：完整 dist/ 运行代码 + src 邮件模板 + 补丁归档 + package.json（排除 .env*、bak、uploads、node_modules）
    rsync("/opt/shushu-auth", os.path.join(server, "shushu-auth"),
          extra=["/backups-2.2.0/", "/backups-*/", "/backup*/", "/files/", "/dist.bak*/", "*.bak*", ".env*", "node_modules/"])
    _copy_one("/opt/shushu-auth/.env.example", os.path.join(server, "shushu-auth", ".env.example"), mask_env=True)
    _copy_one("/opt/shushu-auth/rewards-settings.json", os.path.join(server, "shushu-auth", "rewards-settings.json"), mode=0o644)

    if os.path.isdir("/opt/shushu-mail-relay"):
        rsync("/opt/shushu-mail-relay", os.path.join(server, "shushu-mail-relay"),
              extra=["*.bak*", ".env*", "node_modules/"])

    win = os.path.join(server, "win-shell")
    os.makedirs(win, exist_ok=True)
    for rel in ("neutralino.config.json", "js"):
        p = os.path.join("/opt/win-build/shushu-desktop", rel)
        if os.path.isdir(p):
            rsync(p, os.path.join(win, rel))
        elif os.path.exists(p):
            _copy_one(p, os.path.join(win, os.path.basename(rel)))

    # 4. faka-stack（PHP 源码 + 自定义挂载覆盖文件 + 容器配置；compose 密码替换为 ${VAR}）
    faka = os.path.join(server, "faka-stack")
    os.makedirs(faka, exist_ok=True)
    dc_src = "/opt/faka-stack/docker-compose.yml"
    if os.path.exists(dc_src):
        with open(dc_src, encoding="utf-8", errors="replace") as f:
            dc_txt = _scrub_compose(f.read())
        os.makedirs(faka, exist_ok=True)
        with open(os.path.join(faka, "docker-compose.yml"), "w", encoding="utf-8") as f:
            f.write(dc_txt)
    for rel in ("Dockerfile", "docker-apache.conf", "docker-mpm.conf", "docker-php.ini", "prepare.sh", "mysql-init/01-init.sql.template"):
        _copy_one(os.path.join("/opt/faka-stack", rel), os.path.join(faka, rel))
    rsync("/opt/faka-stack/acg-faka/app", os.path.join(faka, "acg-faka/app"), extra=["vendor/", "runtime/", "storage/", "*.bak*", ".env*"])
    rsync("/opt/faka-stack/mpay/app", os.path.join(faka, "mpay/app"), extra=["vendor/", "runtime/", "storage/", "*.bak*", ".env*"])
    for rel in ("composer.json", "Dockerfile", "docker/docker-compose.yml", "nginx/nginx.conf"):
        _copy_one(os.path.join("/opt/faka-stack/acg-faka", rel), os.path.join(faka, "acg-faka", rel))
    rsync("/opt/faka-stack/acg-faka/docker", os.path.join(faka, "acg-faka/docker"), extra=["vendor/", "*.bak*", ".env*"])
    # 自定义样式与脚本（仅代码扩展名，避免图片膨胀）
    for sub in ("theme", "assets/admin"):
        troot = os.path.join("/opt/faka-stack/acg-faka", sub)
        if os.path.isdir(troot):
            for dp, dns, fns in os.walk(troot):
                for fn in fns:
                    if fn.endswith((".css", ".js", ".html", ".php")) and ".bak" not in fn:
                        full = os.path.join(dp, fn)
                        rel = os.path.relpath(full, "/opt/faka-stack/acg-faka")
                        _copy_one(full, os.path.join(faka, "acg-faka", rel))
    for rel in ("composer.json", "Dockerfile", "docker-nginx.conf", "docker-fpm.conf", "docker-mpm.conf",
               "docker-apache.conf", "docker-php.ini", "docker-entrypoint.sh", "think"):
        _copy_one(os.path.join("/opt/faka-stack/mpay", rel), os.path.join(faka, "mpay", rel))
    with open(os.path.join(faka, "README.md"), "w", encoding="utf-8") as f:
        f.write("# faka-stack / MPAY 收银台栈代码说明\n\n"
                "本目录包含发卡站（acg-faka）与收银台（MPAY）的 PHP 业务源码 `app/`、容器构建文件与自定义挂载覆盖脚本。\n\n"
                "## 刻意排除（安全与体积边界）\n"
                "- 所有 `.env` 与 `.env.*` 备份（数据库密码、商户密钥）；\n"
                "- `mpay-private/`（支付渠道密钥 JSON）、`.cf_api_token`、`credentials.txt`；\n"
                "- `vendor/`（Composer 依赖，构建镜像时由 `composer install` 生成）、`runtime/`（缓存日志）、`public/storage/`（用户上传文件）；\n"
                "- 旧版 `.bak-*` / `.broken-*` 配置备份与历史 `.sql` 订单种子文件。\n\n"
                "本目录的 `docker-compose.yml` 中所有 `*PASSWORD*` / `*SECRET*` / `*TOKEN*` 值已替换为 `\"${变量名}\"`，部署时请在本地 `.env` 中注入真实值。\n")

    # 5. ops-scripts：/usr/local/sbin 下全部 ziwei-*、shushu-* 正式脚本 + 启动包装与备份脚本
    ops = os.path.join(server, "ops-scripts")
    os.makedirs(ops, exist_ok=True)
    for name in sorted(os.listdir("/usr/local/sbin")):
        full = os.path.join("/usr/local/sbin", name)
        if os.path.isfile(full) and name.startswith(("ziwei", "shushu")) and ".bak" not in name:
            _copy_one(full, os.path.join(ops, name), mode=0o755)
    for name in ("start-with-env.py", "backup-site.sh", "cache-clean.sh"):
        _copy_one(os.path.join("/opt/ziwei/backup", name), os.path.join(ops, name), mode=0o755)

    # 6. systemd-units：ziwei-* 与 shushu-* 全部 unit、timer 及 drop-in
    units = os.path.join(server, "systemd-units")
    os.makedirs(units, exist_ok=True)
    for name in sorted(os.listdir("/etc/systemd/system")):
        full = os.path.join("/etc/systemd/system", name)
        if ".bak" in name:
            continue
        if name.startswith(("ziwei", "shushu")) and name.endswith((".service", ".timer")) and os.path.isfile(full):
            _copy_one(full, os.path.join(units, name), mode=0o644)
        elif name.startswith(("ziwei", "shushu")) and name.endswith(".service.d") and os.path.isdir(full):
            for sub in sorted(os.listdir(full)):
                sf = os.path.join(full, sub)
                if os.path.isfile(sf) and sub.endswith(".conf") and ".bak" not in sub:
                    _copy_one(sf, os.path.join(units, name, sub), mode=0o644)

    # 7. nginx-conf 与 cdn-node 配置
    ngx = os.path.join(server, "nginx-conf")
    os.makedirs(ngx, exist_ok=True)
    vhost_dir = "/www/server/panel/vhost/nginx"
    if os.path.isdir(vhost_dir):
        for fn in sorted(os.listdir(vhost_dir)):
            if fn.endswith(".conf") and ".bak" not in fn:
                _copy_one(os.path.join(vhost_dir, fn), os.path.join(ngx, fn), mode=0o644)
    _copy_one("/www/server/nginx/conf/nginx.conf", os.path.join(ngx, "00-nginx-main.conf"), mode=0o644)
    cdn_dir = os.path.join(server, "cdn-node")
    os.makedirs(cdn_dir, exist_ok=True)
    _copy_one("/opt/ziwei/cdn-node-config/cdn.conf", os.path.join(cdn_dir, "cdn.conf"), mode=0o644)
    with open(os.path.join(cdn_dir, "README.md"), "w", encoding="utf-8") as f:
        f.write("# 自建 CDN 边缘节点（快快云）说明\n\n"
                "- 生产位置：快快云节点 `/etc/nginx/sites-available/cdn.conf`（启用链接 `/etc/nginx/sites-enabled/cdn.conf`）。\n"
                "- 纯 nginx 磁盘缓存（`proxy_cache_path /var/cache/nginx/cdn ... max_size=20g`），非 PCDN、不存业务数据/源码/密钥。\n"
                "- 443 SSL `proxy_pass https://$cdn_origin$request_uri`，`Host` 固定主站域名，透传 `X-Cache-Status` 响应头；缓存键 `$scheme$host$uri`（不含 query）。\n"
                "- 仅缓存放行 `/files/`（30d）、`/res/`（12h）、`/assets/`（7d）、`/fonts/`（30d）与精确匹配 `/download.html`、`/app-version.json`、`/favicon.ico`（3m）；80 端口只回 `ok-http` 与证书挑战。\n"
                "- 主机安全基线：SSH 仅密钥登录，UFW 仅放行 80/443 与 22 LIMIT，不放行平台管理端口 `13639` 公网访问。\n")

    # 8. 数据节点脚本与 unit（取主站持久镜像目录）
    dn_src = "/opt/ziwei/server-code-mirror/data-node"
    dn_dst = os.path.join(server, "data-node")
    if os.path.isdir(dn_src):
        shutil.copytree(dn_src, dn_dst, dirs_exist_ok=True)
    with open(os.path.join(dn_dst, "README.md"), "w", encoding="utf-8") as f:
        f.write("# 内网数据节点代码与配置说明\n\n"
                "- 节点内网地址：`10.0.0.20`（主站通过 `shushu-db-tunnel.service` SSH 隧道转发 PostgreSQL `5432 -> 127.0.0.1:15432` 与 MySQL `3306 -> :13307`）。\n"
                "- `scripts/shushu-data-status.py` + `systemd/shushu-data-status.service`（定时刷新 `status.json`）：提供 `8088` 端口状态接口，供主站运维面板探测私网可达性。\n"
                "- `scripts/shushu-data-cleanup.py` + `systemd/shushu-data-cleanup.*`：数据节点存储清理任务。\n"
                "- 数据与资料主副本：`/opt/shushu-data/{datasets,knowledge,downloads,v4,docs}`；受控交接文档 `/opt/shushu-data/docs/`（权限 600）。\n"
                "- 同步策略：主站 `ziwei-data-node-backup.timer` 每 3 天执行 `ziwei-data-node-backup.py` 全量同步代码与资料；安装包上架时同步 4 个正式包至 `/opt/shushu-data/downloads/`。\n")

    # 9. 总 README 与 manifest
    with open(os.path.join(server, "README.md"), "w", encoding="utf-8") as f:
        f.write(SERVER_README_CONTENT)

    # 9.5 对文本脚本/配置内嵌的 PEM 私钥块自动替换为占位符（保留脚本逻辑但不带密钥材料）
    import re as _re0
    pem_pat = _re0.compile(r"-----BEGIN [A-Z ]*" + r"PRIVATE KEY-----\s*\n(?:[A-Za-z0-9+/=]{16,}\s*\n){2,}-----END [A-Z ]*" + r"PRIVATE KEY-----", _re0.S)
    redacted_cnt = 0
    for dp, dns, fns in os.walk(server):
        for fn in fns:
            if not fn.endswith((".sh", ".py", ".js", ".mjs", ".php", ".conf", ".service")):
                continue
            fp = os.path.join(dp, fn)
            try:
                txt = open(fp, encoding="utf-8").read()
            except Exception:
                continue
            if "PRIVATE KEY-----" in txt and "BEGIN" in txt:
                new_txt, n = pem_pat.subn("<REDACTED_PRIVATE_KEY_PEM_BLOCK>", txt)
                if n:
                    open(fp, "w", encoding="utf-8").write(new_txt)
                    redacted_cnt += n
    if redacted_cnt:
        log(f"server: redacted {redacted_cnt} inline PEM private key block(s) before snapshot")

    # 10. 入库前强制安检（发现敏感文件名、私钥块或硬编码 token 直接中止推送）
    import re as _re
    forbidden_names = {".env", "config.json", "credentials.txt", ".cf_api_token"}
    secret_pat = _re.compile(r"(-----BEGIN [A-Z ]*" + r"PRIVATE KEY-----\s*\n[A-Za-z0-9+/=]{16,}|ghp_[A-Za-z0-9]" + r"{20,}|github_pat_[A-Za-z0-9_]" + r"{20,})")
    problems = []
    for dp, dns, fns in os.walk(server):
        for fn in fns:
            fp = os.path.join(dp, fn)
            rel = os.path.relpath(fp, server)
            if fn in forbidden_names or (fn.startswith(".env") and fn != ".env.example"):
                problems.append(("forbidden-file", rel))
            if fn.endswith((".pem", ".key", ".jks", ".keystore", ".p12")):
                problems.append(("key-material-ext", rel))
            if "mpay-private" in rel or ".bak" in fn:
                problems.append(("backup-or-channel", rel))
            if os.path.getsize(fp) < 5 * 1024 * 1024 and not fn.endswith((".png", ".jpg", ".ico", ".woff2", ".gif", ".webp")):
                raw = open(fp, "rb").read()
                txt = raw.decode("utf-8", errors="ignore")
                if secret_pat.search(txt):
                    problems.append(("hardcoded-secret-pattern", rel))
    if problems:
        raise RuntimeError(f"server snapshot security gate blocked push: {problems[:20]}")

    m = manifest(repo, "server", "服务器全量源码与运维配置快照（含后端 dist、PHP 代码、nginx、systemd、CDN、数据节点脚本）；不含 .env/私钥/支付渠道密钥/备份/依赖目录")
    with open(os.path.join(repo, "manifest.json"), "w") as f:
        json.dump(m, f, ensure_ascii=False, indent=2)
    return m


def main():
    if len(sys.argv) != 2 or sys.argv[1] != "server":
        print("usage: ziwei-github-sync.py server", file=sys.stderr)
        return 2
    env = load_env(GH_ENV)
    token = env.get("GH_TOKEN", "")
    if not token:
        log("缺少 GH_TOKEN")
        return 1
    branch = "main"
    repo = os.path.join(WORK_ROOT, branch + "-repo")
    git_repo(repo, branch)
    # 先对齐远端最新提交，避免本地陈旧的 app-flutter/ 在快照提交时把
    # 云端推送的新版 App 源码覆盖回旧版本。
    genv = os.environ.copy()
    genv['GIT_ASKPASS'] = '/usr/local/sbin/ziwei-git-askpass.sh'
    genv['GIT_TERMINAL_PROMPT'] = '0'
    genv.setdefault('https_proxy', 'http://127.0.0.1:7890')
    genv.setdefault('http_proxy', 'http://127.0.0.1:7890')
    fetched = run(['git', 'fetch', 'origin', branch], cwd=repo, check=False, quiet=True, env=genv)
    if fetched.returncode == 0:
        run(['git', 'reset', '--hard', 'FETCH_HEAD'], cwd=repo, check=False, quiet=True)
    m = build_server(repo)
    sig_items = []
    for root, dirs, files in os.walk(os.path.join(repo, "server")):
        dirs[:] = [d for d in dirs if d != ".git"]
        for fn in sorted(files):
            fp = os.path.join(root, fn)
            rel = os.path.relpath(fp, repo)
            with open(fp, "rb") as fh:
                sig_items.append((rel, hashlib.sha256(fh.read()).hexdigest()))
    sig = hashlib.sha256(json.dumps(sig_items, sort_keys=True).encode()).hexdigest()
    sig_file = os.path.join(WORK_ROOT, "server-signature.txt")
    old_sig = open(sig_file).read().strip() if os.path.exists(sig_file) else ""
    if old_sig == sig and os.path.isdir(os.path.join(repo, ".git")):
        chk = run(["git", "show-ref", "--verify", "--quiet", f"refs/remotes/origin/{branch}"], cwd=repo, check=False, quiet=True)
        if chk.returncode == 0:
            run(["git", "checkout", "--", "manifest.json"], cwd=repo, check=False, quiet=True)
            log("server: 远端无变化，跳过")
            return 0
    with open(sig_file, "w") as fh:
        fh.write(sig)
    commit_push(repo, branch, token, f"server: auto snapshot {datetime.now().strftime('%Y-%m-%d %H:%M')} ({m['total_files']} files, {m['total_bytes']} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
