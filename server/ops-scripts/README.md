# ops-scripts — 运维包装、备份与快照同步脚本

本目录收录主站 `/opt/ziwei/backup/` 与 `/usr/local/sbin/` 下的核心运维脚本（已排除 git 口令读取辅助脚本与 `.bak` 备份）。

## 核心脚本说明

- `start-with-env.py`：**生产环境变量内存解密注入包装器**。
  - 用法：作为 systemd `ExecStart` 的包装命令调用，从环境变量或参数指定的加密文件（默认 `/etc/ziwei/env.enc`）读取密文，调用 `openssl enc -d -aes-256-cbc` 使用密钥文件 `/etc/ziwei/secret.key` 解密，将得到的 `KEY=VALUE` 写入 tmpfs 目录下的环境文件（`/run/ziwei-env` 或 `/run/ziwei-ops-env`，权限 `600`）并设置子进程环境变量后启动真实服务进程。
  - **安全特性**：明文只在内存和 `/run`（tmpfs 内存盘）短暂存在，不写物理磁盘；配套 systemd `ExecStopPost` 在停止服务时删除临时环境文件。
  - 依赖系统安装 `openssl`，且 `/etc/ziwei/secret.key`（权限 `600`）由管理员预先在服务器本地生成。**`/etc/ziwei/` 密钥目录绝不能提交到任何仓库。**
- `backup-site.sh`：主站站点与关键配置定时本地备份脚本（由 `ziwei-backup.timer` 每日 03:47 触发）。
- `cache-clean.sh`：缓存清理维护脚本。
- `ziwei-github-sync.py`：**服务端快照生成脚本参考**。它会扫描敏感文件并拦截包含真实 PEM 私钥块或明文 `.env` 的快照推送。
- 其他运维维护 `.sh` / `.py` 小工具。

## 使用说明

脚本中涉及服务器 IP、内网地址、SSH 端口等均已替换为公开占位符（`203.0.113.10` 等）或标准端口 `22`，使用前请按实际环境调整。脚本需要 root 权限写入 `/etc/systemd` 或重启系统服务时，请确认在测试环境验证无误后再在生产执行。
