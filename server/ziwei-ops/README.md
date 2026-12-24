# ziwei-ops — 运维面板（当前公开版本 v2.6.3 / 2000063）

本目录是墨荆运维监控面板完整源码快照。生产由 systemd 单元 `ziwei-ops.service` 运行，绑定内网网卡地址（对外经 nginx `/ops/` 路径反向代理），**所有 `/ops/api/*` 接口必须登录后才能访问（未登录一律返回 HTTP 401）**。

## 文件说明

- `server.js`：零外部框架的 Node.js HTTP 服务入口。包含：
  - 管理员登录与会话 Cookie（HttpOnly）校验，登录限流与 Fail2ban 联动日志；
  - 系统与业务巡检采集（CPU/内存/磁盘、核心 systemd 服务 `ziwei`/`shushu-auth`/`ziwei-ops`、Docker 业务容器状态、数据节点私网延迟、HTTPS 证书到期天数、SSH 密钥登录与密码登录禁用核查、UFW 防火墙与 Fail2ban 状态、DDNS 同步状态、最近备份点、安装包 CDN 缓存命中核查）；
  - 路由处理：
    - `/api/auth`：面板登录、登出、会话检查；
    - `/api/overview`（及概览数据接口）：总览卡片与健康分；
    - `/api/cdn`：安装包 CDN 缓存详情（支持 `?refresh=1` 强制重查，按现役 4 包合并节点 HIT 与 Cloudflare 边缘 HIT 计算 `effectiveCache`）；
    - `/api/release/check`：发布完整性自检，返回 `{ ok, items: [{ id, label, ok, detail }] }`；
    - `/api/auth-policy`：**只读认证策略与平台矩阵核对**（实现位于 `lib/auth_policy_monitor.js`，需要面板登录态，不发测试邮件、不做模型测活）；
    - `/api/alerts`：告警中心当前告警与历史恢复记录。
- `dashboard.html`：运维面板单页前端（墨金纸感风格、移动端适配、底部导航「总览/服务器/API/用户/更多」、总览健康分与巡检明细、告警中心「立即检测」）。眉标显示当前面板版本号。
- `ops-version.json`：面板自身版本号与版本码（当前 `versionName: "2.6.3"`、`versionCode: 2000063`）。**每次修改面板后必须递增版本号并更新 `dashboard.html` 内版本标识再重新发布，严禁复用同一版本号。**
- `lib/`：
  - `auth_policy_monitor.js`：只读检查 `shushu-auth` 的人机验证免邮箱码注册补丁、本人邮箱验证归属保护、当前客户端 `versionName`/`versionCode` 与 4 包平台矩阵（`expectedCount`、`activeCount`、`retiredRemoved`）。返回嵌套结构 `appVersion.platformMatrix`。
  - `faka_points.js`：发卡/积分对账辅助模块。
  - `security_baseline_ledger.json`：安全基线台账数据（已做敏感脱敏）。
- `smoke-test.py`：只读冒烟测试脚本（19 项检查）。运行方式：
  ```bash
  python3 smoke-test.py
  ```
  期望输出 `SUMMARY: 19 passed, 0 failed`。
- `fonts/`：面板内嵌字体。

## 配置与部署说明

1. 本目录**不含生产 `config.json`**（里面有真实管理员密码哈希、节点 IP/凭据引用等，已被 `.gitignore` 与同步规则双重排除）。自建时需自行创建 `config.json`（字段结构参考 `server.js` 中的配置加载逻辑），并设置 `chmod 600 config.json`。
2. 通过环境变量或私有 `config.json` 配置监听地址端口、管理会话密钥、Cloudflare Zone/Token（查缓存与清缓存用，可选）等。生产环境使用加密环境注入文件（参考 [../systemd-units/](../systemd-units/) 中 `ziwei-ops.service.d/` 配置）。
3. 部署完整步骤见 [《服务端部署指南》](../../docs/服务端部署指南.md)。
