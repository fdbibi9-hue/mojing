# systemd-units — 主站 systemd 服务、定时器与 drop-in 配置

本目录收录主站 `/etc/systemd/system/` 下所有以 `ziwei` 或 `shushu` 开头的 `.service`、`.timer` 单元文件以及 `.service.d/*.conf` 覆盖配置。

## 核心服务单元

- `ziwei.service`：**Next.js 主站服务本体**（监听 `127.0.0.1:3000`）。
- `shushu-auth.service`：**认证与积分后端服务**（`WorkingDirectory=/opt/shushu-auth`，`EnvironmentFile=/opt/shushu-auth/.env`，启动 `node dist/main.js` 监听 `127.0.0.1:3100`）。
- `ziwei-ops.service`：**运维面板服务**。
- `shushu-db-tunnel.service`：**数据库 SSH 隧道服务**。通过 `ssh -N -L ...` 把数据节点的 PostgreSQL（`127.0.0.1:5432` → 主站 `127.0.0.1:15432`）与 MySQL（`3306` → `13307`）通过加密 SSH 隧道映射到主站，主站后端连接本机 `15432` 即可访问数据节点数据库。配置中含 `Restart=always` 自动重连。

## 定时器（`.timer`）

- `ziwei-github-server.timer`：每 15 分钟触发一次私有仓服务端代码快照同步服务（配合文件监听 watcher 可在文件变动后防抖 30 秒触发）。
- `ziwei-data-node-backup.timer`：每 **3 天**触发一次数据节点全量同步（`OnUnitActiveSec=3d`）。
- `shushu-db-backup-sync.timer`：每天 `04:40` 触发数据库备份同步。
- `ziwei-backup.timer`：每天 `03:47` 触发主站本地备份。
- 其他与数据/证书/缓存清理相关的 `.timer`（具体触发周期直接查看各文件中的 `[Timer]` 段）。

## `.service.d/` 环境注入覆盖配置（drop-in）

如 `ziwei.service.d/`、`ziwei-ops.service.d/` 下的 `env.conf` 等文件：通过 `EnvironmentFile=-/run/ziwei-env`（tmpfs 内存文件）或 `ExecStart` 包装脚本调用 `start-with-env.py` 把 AES 加密的 `/etc/ziwei/env.enc` 解密进内存环境变量，避免明文密钥落盘。同时包含 `ExecStopPost=/bin/rm -f /run/ziwei-env` 等清理钩子。

## 部署提示

1. 单元文件中 `ExecStart` 里的 node 路径（如 `/opt/node22/bin/node`）请与你服务器上 Node 22 的实际安装路径一致。
2. 涉及 SSH 私钥文件路径（如 `id_ed25519_data_node`）的配置，请替换为你自己服务器上实际生成的私钥文件名并确保权限 `600`。
3. 将自定义的 `.service` / `.timer` 复制到 `/etc/systemd/system/` 后执行：
   ```bash
   systemctl daemon-reload
   systemctl enable --now <服务名>.service
   ```
