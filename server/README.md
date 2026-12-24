# 墨荆服务端源码总览（公开脱敏版）

本目录（`server/`）包含墨荆线上服务端 **全部核心子系统的真实源码与配置模板**（经严格安全脱敏，不含任何真实密码、密钥、token、私钥、生产 IP 或用户数据）。

> 配套文档：
> - 项目总入口与客户端说明：[`../README.md`](../README.md)
> - 分步自建部署手册（含环境变量填写清单）：[`../docs/服务端部署指南.md`](../docs/服务端部署指南.md)
> - 全部客户端 API 请求/响应契约：[`../docs/API接口说明.md`](../docs/API接口说明.md)
> - 脱敏规则与占位符图例：[`../docs/安全与脱敏说明.md`](../docs/安全与脱敏说明.md)

---

## 一、目录结构与文件规模

```
server/
├── README.md                # 本文件
├── ziwei-doushu/            # ① Next.js 官网与 API 主站（TypeScript）
├── shushu-auth/             # ② NestJS 认证与积分服务（含完整 dist/ 编译产物与 src/ 源文件）
├── ziwei-ops/               # ③ 运维面板 v2.6.4（Node.js 原生 HTTP + 前端单页 dashboard.html）
├── faka-stack/              # ④ 发卡（acg-faka）+ 收银台（MPAY）PHP 源码与 Docker Compose
├── nginx-conf/              # ⑤ 主站、支付、直连、邮箱与状态监控 nginx 配置
├── systemd-units/           # ⑥ 全部 systemd .service / .timer 单元与 .service.d drop-in
├── ops-scripts/             # ⑦ 备份同步、缓存清理、环境注入包装器、快照脚本
├── cdn-node/                # ⑧ 自建 CDN 缓存节点 nginx 配置
└── data-node/               # ⑨ 数据节点状态采集、备份清理脚本与 systemd 单元
```

各子系统文件均已剔除 `node_modules`、`.next` 构建缓存、`__pycache__`、`.env`、`.bak` 历史备份、运维 `config.json`（密码文件）、大体积音乐 MP3 与安装包二进制，**保留所有业务运行必需的代码**（例如 `shushu-auth/dist/` 完整编译产物可直接 `node dist/main.js` 运行，无需先编译 TypeScript）。

---

## 二、各子系统详细说明

### 1. `ziwei-doushu/` — Next.js 官网与 API 主站

> 2.3.0 更新要点：`lib/ai/model-group-config.ts`（11 个模型群组、默认组 `deepseek`、`heuristicGroup` 新增 qwen/kimi/hunyuan/minimax/mimo 规则且未知模型仍兜底 `other_cn`）、`lib/ai/model-access.ts`（按 `x-auth-token` 查 `modelGroups` 过滤、空值兜底 deepseek）、`lib/ai/model-policy.ts`（22 个 `TEXT_DISPLAY_IDS`）、`app/api/models/route.ts`（标准化 `LABELS`）、`components/AuthPanel.tsx`（`V1.0.19`）均已同步。仓库 `data/` 目录附带 `model-groups.json`（11 组定义与显式映射）、`model-scores.json`（评分配置）与 `ai-model-pool.json`（视觉池与动态来源），自建部署时一并复制。

- **技术栈**：Next.js（App Router，`package.json` 声明依赖）、React、TypeScript、`pg`（PostgreSQL 客户端）、Node.js `runtime = 'nodejs'`。
- **包含内容**：
  - `app/`：官网页面（首页、排盘工作台、知识库、音乐等）与 `app/api/` 下 **30 个 API 路由文件（`route.ts`）**。
  - `components/`：前端全部 React 组件（命盘盘面对照、AI 解读面板、流式对话 `ReadingChat` / `ChatPanel`、AuthPanel 登录注册组件、版本更新组件 `AndroidUpdater` / `DesktopUpdater` / `WebHotUpdate` 等）。
  - `lib/`：核心业务库 ——
    - `lib/ai/`：模型池与策略（`model-policy.ts` 文字组随机/智能调度、`model-access.ts` 账号模型分组鉴权、`upstream.ts` 多上游解析与 `isImageOnlyModel` 视觉模型过滤、`vision.ts` 手相面相视觉标签、`answer-stream.ts` 流式拼接与故障静默切换）；
    - `lib/api/`：积分扣费守卫 `points-guard.ts`（AI 全站 1 分钟 60 次频率保护与 5 分钟冷却、9 折验证折扣）、频率限制 `rate-limit.ts`、音乐防护 `music-guard.ts`、AI 防滥用 `ai-guard.ts`；
    - `lib/shushu/`、`lib/bazi/`、`lib/ziwei/`、`lib/local-insight/`：服务端排盘、术数与本地模板解读；
    - `lib/purchase/mpay.ts`：MPAY 下单、支付 URL 规范化（内网 `http://127.0.0.1:18082/cashier/...` 自动改写为外网收款域名）、PostgreSQL 订单记录与幂等状态核对；
    - `lib/music/`：音乐搜索、流式 token 签名、缓存策略。
  - `middleware.ts`：请求来源与 Host 安全校验（防跨站非法调用 API），内置本地回环（`localhost` / `127.0.0.1`）放行。
  - `scripts/`：构建、数据生成、维护脚本（公开仓已剔除含历史探针测试的 `scripts/regression/` 和模型压测 `bench-providers.ts`，保持零测活定位）。
  - `public/`：页面静态资源 `index.html`、`download.html`、`app-version.json`、前端运行时 JS/CSS、`fonts/` 字体、`auth/` 邮件确认/重置落地页、`res/` 热更模板与图标（**不含 MP3 与安装包二进制**）。
  - `.env.example`、`next.config.js`、`tsconfig.json`、`package.json` + `package-lock.json`。

### 2. `shushu-auth/` — NestJS 认证与积分服务

- **技术栈**：NestJS、TypeORM（PostgreSQL 数据库）、Passport JWT（`jwt` 与 `jwt-refresh` 双策略）、`class-validator` DTO 校验、Swagger 注解、Nodemailer / SMTP 邮件服务。
- **运行入口**：`node dist/main.js`（`package.json` 的 `start` 脚本也是执行编译产物；监听 `127.0.0.1:3100`，全局 API 前缀 `/api/v1`）。
- **核心目录**：
  - `dist/`：**完整编译后 JavaScript 与 TypeScript 声明文件（`.d.ts`）**，生产直接运行目录，包含全部业务模块：
    - `dist/auth/`：认证主逻辑（`auth.service.js`、`auth.controller.js`）+ **人机验证工具 `captcha.util.js`**（HMAC-SHA256 挑战生成与验证、IP 固定窗口限流器 `RateLimiter`）+ `dto/` 请求校验类。
    - `dist/rewards/`：积分与邀请体系（`rewards.service.js` 积分账本与折扣计算、`invite-code.service.js` 邀请码校验与自动生码、`referral.service.js` 邀请奖励结算 —— **邮箱验证后幂等发放，`referralRewardedAt` + 行锁防重**、`redemption.service.js` 卡密兑换、`admin.controller.js` 后台发码与调分管理）。
    - `dist/users/`、`dist/session/`、`dist/roles/`、`dist/statuses/`：用户、会话与刷新令牌、角色与状态管理。
    - `dist/mail/`、`dist/mailer/`、`dist/auth-apple/`、`dist/auth-google/`、`dist/auth-facebook/`、`dist/social/`：邮件发送、模板渲染与第三方社交登录适配。
  - `src/`：部分自定义源文件（如 `src/mail/mail-templates/` 邮件 HTML 模板、配置说明等；标准 NestJS 业务源逻辑编译后完整保留在 `dist/`，可直接阅读 JS 与 `.d.ts`）。
  - `patches-reg-2210/`：v2.2.10 注册免邮箱验证码 + 人机验证、邮箱验证本人归属保护与邀请奖励延后结算的**补丁源码与单元测试脚本 `test/test_auth_patch.js`**（测试里的邀请码已替换为 `DEMO_BOOTSTRAP_CODE_001` 演示值）。这份补丁归档便于审计新流程改动与复跑逻辑测试。
  - `.env.example`：已脱敏环境变量模板（所有密码/密钥均为 `<FILL_VIA_ENV>` 占位）。
  - `rewards-settings.json`：积分出厂配置（`chart:10`、`local:0`、`quick:30`、`full:50`、`checkin:1000`、`discount:0.9`、`defaultPoints:1000`、`referralBonus:1000`、`musicDownloadCost:1000`、`musicDownloadDailyLimit:1` 等）。
  - `docs/`：认证服务附带的 `API.md`、`auth.md`、`architecture.md`、`SECURITY.md` 等参考文档。

### 3. `ziwei-ops/` — 运维面板（v2.6.4 / `2000064`）

- **技术栈**：Node.js 原生 `http` / `child_process` / `fs` 模块，无重型第三方框架；前端单页 `dashboard.html`（内联 JS + CSS）。
- **文件组成**：
  - `server.js`：面板主服务（监听端口与绑定 IP 从环境变量 `OPS_BIND_HOST` 或私有 `config.json` 读取），所有 `/ops/api/*` 接口均需会话登录保护，未登录返回 `401`。
  - `dashboard.html`：运维面板完整前端界面（总览、主服务器、数据服务器、宝塔/组件、网页与 CDN、API、用户、更多等分页签）。
  - `lib/` 核心只读与业务模块：
    - `lib/auth_policy_monitor.js`：**只读认证与平台矩阵核对模块（v2.6.4 起兼容 `V1.0.19` 标签）**，对应登录保护接口 `/api/auth-policy`。只读检查本地文件与 `systemctl is-active`，输出 `registration.captchaPatchLive`、`registration.codeOptionalPatch`、`emailVerify.ownEmailGuard`、`appVersion.versionName` / `versionCode` 与嵌套在 `appVersion` 下的 `platformMatrix`（`expectedCount: 4`、`activeCount: 4`、`retiredRemoved` 等）——**不发测试邮件、不做模型测活、不发外部探测请求**。
    - `lib/faka_coupons.js`、`faka_points.js`：卡密与积分对账辅助模块。
  - `ops-version.json`：面板版本标识（`2.6.4` / `2000064`）。
  - `smoke-test.py`：19 项纯只读冒烟测试脚本（运行 `python3 smoke-test.py` 期望输出 `SUMMARY: 19 passed, 0 failed`）。
  - `lib/security_baseline_ledger.json`：安全基线整改台账记录（IP 已脱敏）。
- **故意不包含的文件**：生产 `config.json`（含运维密码/PIN/密钥）与运行时 `data/` 目录。部署前按 `docs/服务端部署指南.md` 第七章自行创建 `config.json`（权限 `600`）。

### 4. `faka-stack/` — 发卡与收银台栈

- **技术栈**：PHP 8（acg-faka 发卡系统 + MPAY 聚合收银/支付网关）、MySQL/MariaDB、Redis、Docker Compose（内置 `cloudflared` 隧道模板）。
- **内容**：全部 PHP 控制器、服务、支付通道实现（如 `mpay/app/http/api/controller/EpayV1Controller.php`）、Dockerfile、`acg-ssl-*.sh` 证书脚本、PHP-FPM / nginx 配置、自定义挂载代码与 `docker-compose.yml`。
- **脱敏细节**：`docker-compose.yml` 中所有密码、后台口令、`TUNNEL_TOKEN` 等均已改为 `"${VAR}"` 环境变量插值，使用前必须在 `/opt/faka-stack/.env` 中填写自己的随机强密码。

### 5. `nginx-conf/` — 反向代理与静态策略配置

包含主站 HTTPS 配置（`shushu.cyou.conf`）、宝塔主配置（`00-nginx-main.conf`）、直连 IP 支付与 API 转发（`ip-direct.conf`）、MPAY 8088 监听（`mpay-8088.conf`）、邮箱管理面板反代（`mail.shushu.cyou.conf`）、PHP-FPM 状态页等模板。核心策略：
- 认证接口 `limit_req` 限速与真实 IP（`CF-Connecting-IP`）提取注释；
- 安装包只精确放行现役 4 个文件名，退役包与旧包返回 `410`；
- `/cashier/`、`/mapi.php`、`/storage/` 反代到 `127.0.0.1:18082`；`/api/` 中发卡相关路径按前缀分流到 `18081`；
- `/ops/` 运维面板反代与访问保护。

### 6. `systemd-units/` — 服务与定时器单元

包含 `shushu-auth.service`、`ziwei.service` 及其 `ziwei.service.d/*.conf` drop-in、`ziwei-ops.service` 与 `ziwei-ops.service.d/*.conf`（含 `env.conf` 加密环境注入引用）、`shushu-db-tunnel.service`（PostgreSQL `15432` 与 MySQL `13307` 隧道转发）以及备份、数据库同步、GitHub 服务端快照等 `.timer` / `.service` 单元。

### 7. `ops-scripts/` — 服务器运维脚本

- `start-with-env.py`：AES 加密环境变量文件的读取注入包装器（解密到 tmpfs `/run/...-env` 后设置子进程环境启动，退出时清理）。
- `backup-site.sh`、`shushu-db-backup-sync.sh`、`cache-clean.sh`：站点文件备份、`pg_dump -Fc` 数据库备份同步与缓存清理脚本。
- `ziwei-github-sync.py`：作者自用「服务端代码快照到私有 GitHub 仓」脚本（公开仓已把私有仓地址改为 `YOUR_ORG/YOUR_PRIVATE_REPO` 占位；自建用户可选择不用）。
- 其他日常辅助维护脚本（已排除只用于读取 GitHub 口令的 `ziwei-git-askpass.sh`）。

### 8. `cdn-node/` 与 `data-node/` — 边缘节点与数据节点

- `cdn-node/cdn.conf`：独立 VPS 纯 nginx 只读安装包缓存节点配置（缓存键规范化、`proxy_cache` 磁盘缓存、HIT 状态响应头供运维核对）。
- `data-node/scripts/`：`shushu-data-status.py`（只读状态采集）、`shushu-data-cleanup.py`（过期备份清理）。
- `data-node/systemd/`：数据节点侧 4 个服务/定时单元文件。

---

## 三、端口与反向代理路径速查表

| 外部请求路径（示意） | nginx / Next 转发目标 | 说明 |
|---|---|---|
| `/`（页面） | `http://127.0.0.1:3000` | Next.js SSR / 静态页 |
| `/api/auth/v1/*` | Next `app/api/auth/[...path]` → `http://127.0.0.1:3100/api/v1/*` | 认证与积分接口；自动把 `x-auth-token` 转为 `Authorization: Bearer`；去掉重复 `v1` |
| `/api/interpret` 等 30 个 API | `http://127.0.0.1:3000` | Next 自身 API 路由 |
| `/download.html`、`/app-version.json` | 静态直出（或反代 Next public） | 建议 `Cache-Control: no-cache` 或短缓存 |
| 4 个正式安装包路径 | 静态文件精确匹配 | CDN 长缓存；退役包与旧文件名 `return 410` |
| `/cashier/`、`/mapi.php`、`/storage/`、`/mpay-assets/` | `http://127.0.0.1:18082` | MPAY 收银台 |
| `/api/cashier/` | `http://127.0.0.1:18082` | MPAY API |
| 发卡 `/api/` 指定前缀（见 `ip-direct.conf`） | `http://127.0.0.1:18081` | acg-faka 发卡接口 |
| `/ops/`、`/ops/api/*` | 运维面板端口（默认示例 `32190`） | **必须鉴权**，未登录 `401` |

---

## 四、环境变量管理安全建议

1. **`shushu-auth`** 直接读取进程环境变量，支持 `EnvironmentFile=/opt/shushu-auth/.env`（文件权限 `600`，不入 git）。
2. **Next.js (`ziwei`) 与运维面板 (`ziwei-ops`)** 在生产上使用 `/etc/ziwei/env.enc`（AES-256-CBC 加密）配合 `/etc/ziwei/secret.key` 解密密钥实现「磁盘不落明文环境文件」：
   - `start-with-env.py` 在启动时调用 `openssl` 解密到 `/run/ziwei-env`（tmpfs 内存文件系统）供加载，停止服务时通过 `ExecStopPost` 删除临时环境文件。
   - **`/etc/ziwei/` 目录与 `env.enc`、`secret.key` 绝不进入任何 Git 仓库（私有公开都不行）**。
   - 自建用户如果不需要这套加密注入机制，直接使用 systemd `EnvironmentFile=/路径/.env`（权限 `600`）同样安全简单。
3. **所有 `.env` 与 `config.json` 权限统一设为 `600`**（`chmod 600`），属主限定为运行服务的账号。

---

## 五、脱敏占位符速查（自建时全局搜索替换）

在本目录中，你会看到以下保留占位 IP，含义如下（详细表见 `../docs/安全与脱敏说明.md`）：

- `203.0.113.10` → 主站公网 IP 占位（RFC 5737 文档地址）
- `198.51.100.20` → CDN 节点公网 IP 占位（RFC 5737 文档地址）
- `10.0.0.10` → 主站内网 IP 占位
- `10.0.0.20` → 数据节点内网 IP 占位
- `127.0.0.1` → 本机回环（真实生产也是如此绑定，自建单机通常无需改）

建议自建时先全局搜索这几个占位 IP，按你的真实服务器拓扑替换，再执行 `nginx -t` 与单元启动检查。
