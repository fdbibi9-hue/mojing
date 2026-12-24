# faka-stack — 发卡商城（acg-faka）与收银台（MPAY）Docker 编排栈

本目录是墨荆积分内购/卡密售卖链路的容器化部署源码（PHP 发卡系统 + PHP MPAY 易支付收银台），生产通过 Docker Compose 编排，MySQL 存储订单与商品数据，Redis 提供缓存与会话支持。

## 端口与对外路径

| 组件 | 容器内端口 | 主站宿主映射（仅回环） | 对外访问路径 |
|---|---|---|---|
| 发卡商城（`acg` 容器） | 80 | `127.0.0.1:18081` | 主站域名发卡相关路径（由 nginx 反代） |
| 收银台（`mpay` 容器） | 80 | `127.0.0.1:18082` | nginx 反代 `/cashier/`、`/mapi.php`、`/api/cashier/`、`/mpay-assets/`、`/storage/` |

Next 主站内购下单（`server/ziwei-doushu/lib/purchase/mpay.ts`）通过 `MPAY_BASE`（默认 `http://127.0.0.1:18082`）向收银台发起下单，支付完成后由 MPAY 回调主站 `/api/purchase/notify` 验签入账积分。

## 目录与文件说明

- `docker-compose.yml`：服务编排定义（acg、mpay、mysql、redis 等容器及挂载卷、端口映射）。
  - **脱敏处理**：所有涉及 `PASSWORD` / `SECRET` / `TOKEN` / `KEY` 的环境变量值在公开仓统一改为 `${VAR_NAME}` 环境变量引用占位。**部署时必须通过外部 `.env` 文件或环境变量提供真实强密码**，不要把明文密码写回提交到仓库。
- `app/`、`docker/`：acg-faka 容器应用源码覆盖层与容器启动/初始化脚本、nginx/php 配置、Dockerfile 构建定义。
- MPAY 收银台源码与自定义挂载文件：支付通道插件、订单回调逻辑、收银台前端静态资源等。
- **敏感文件不入库**（已在同步时排除）：`.env`、`.cf_api_token`、`credentials.txt`、`mpay-private`（支付商户私钥文件）等。自建时请在服务器本地创建并执行 `chmod 600`。

## 自建启动简要步骤

1. 准备 MySQL 与 Redis 连接环境变量以及 MPAY 商户密钥文件。
2. 配置 nginx 将 `/cashier/`、`/mapi.php` 等路径反代到 `127.0.0.1:18082`（模板见 [../nginx-conf/](../nginx-conf/)）。
3. 启动：
   ```bash
   cd server/faka-stack
   # 确保 .env 已配置好所有 ${...} 引用的变量
   docker compose up -d --build
   docker compose ps
   ```
