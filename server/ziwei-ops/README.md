# ziwei-ops — 运维面板（当前公开版本 v2.6.4 / 2000064）

本目录是墨荆运维监控面板完整源码快照。生产由 systemd 单元 `ziwei-ops.service` 运行，绑定内网网卡地址（对外经 nginx `/ops/` 路径反向代理），**所有 `/ops/api/*` 接口必须登录后才能访问（未登录一律返回 HTTP 401）**。

## 文件说明

- `server.js`：零外部框架的 Node.js HTTP 服务入口。包含：
  - 管理员登录与会话 Cookie（HttpOnly）校验，登录限流与 Fail2ban 联动日志；
  - 系统与业务巡检采集（CPU/内存/磁盘、核心 systemd 服务 `ziwei`/`shushu-auth`/`ziwei-ops`、Docker 业务容器状态、数据节点私网延迟、HTTPS 证书到期天数、SSH 密钥登录与密码登录禁用核查、UFW 防火墙与 Fail2ban 状态、DDNS 同步状态、最近备份点、安装包 CDN 缓存命中核查）；
  - 11 个模型群组定义 `MODEL_GROUP_DEFS`（`chatgpt`、`gemini`、`claude`、`deepseek`、`glm`、`qwen`、`hunyuan`、`kimi`、`mimo`、`minimax`、`other_cn`）与 `MODEL_GROUP_IDS`、`heuristicGroup`（与主站 `model-group-config.ts` 同步，含 `minimax` 先于 `mimo` 的顺序与未知兜底 `other_cn`）、`TEXT_ORDER`（非动态项并集恰为 22 个固定文字模型）；
  - 用户群组读写接口：
    - `GET /api/model-groups`（30 秒只读缓存，返回 `groups` 11 组、`modelGroups` 映射、`models`、用户 `users` 及其 `groups`）；
    - `POST /api/model-groups/save`（保存全局显式模型→群组映射）；
    - `POST /api/model-groups/user`（参数 `{userId, groups}`，空 `groups` 返回 400「至少选择一个模型群组」）；
    - `POST /api/model-groups/users/batch`（参数 `{mode: add/remove/replace, userIds, groups}`，单次最多 500 用户；移除导致某用户群组清空时跳过并记入 `skipped`）；
  - 其它核心只读路由：`/api/auth`（登录/登出/会话）、`/api/overview`、`/api/cdn`（`?refresh=1` 强制重查）、`/api/release/check`、`/api/auth-policy`、`/api/alerts`（`?refresh=1`）、`/api/health`。
- `dashboard.html`：运维面板单页前端（墨金纸感风格、移动端适配、底部导航「总览/服务器/API/用户/更多」、总览健康分与巡检明细、告警中心「立即检测」、模型分组与用户群组管理，已写明「所有用户默认仅开通 DeepSeek，新注册也默认只开 DeepSeek」提示）。眉标显示 `V2.6.4` 版本标识。
- `ops-version.json`：面板自身版本号与版本码（当前 `versionName: "2.6.4"`、`versionCode: 2000064`）。**每次修改面板后必须递增版本号并更新 `dashboard.html` 内版本标识再重新发布，严禁复用同一版本号。**
- `faka_points.js`（位于目录根目录，`server.js` 通过 `require('./faka_points')` 加载）：发卡/积分与模型群组自动发放模块：
  - 内含 `MODEL_CODE_GROUPS`（15 个商品 Code → 模型群组数组的映射）、`groupsFromCommodity(name, code)`、`benefitsFromCommodity(name, code)`（两个位置字符串参数；积分由 `pointsFromName` 匹配「数字+积分」，纯 `MODEL_*` 套餐积分为 0）；
  - `autoIssue` 扫描已支付订单调用 `approve` 自动发放，按订单 `contact` 邮箱匹配注册账号，与现有群组求并集后写回 PostgreSQL，并在 MySQL `faka_model_issue` 表记录审计发放记录防重复发放；`parseGroups` 排除 `other_cn`。
- `faka_coupons.js`（位于目录根目录）：发卡优惠券/折扣配置辅助模块（`require('./faka_coupons')`）。
- `lib/`（8 个文件）：
  - `auth_policy_monitor.js`：只读检查 `shushu-auth` 的人机验证免邮箱码注册补丁、本人邮箱验证归属保护、`AuthPanel.tsx` 版本标签（兼容 `V1.0.19`）、当前客户端 `versionName`/`versionCode` 与 4 包平台矩阵（`expectedCount: 4`、`activeCount: 4`、`retiredRemoved`），返回嵌套结构 `appVersion.platformMatrix`。
  - `cdn_monitor.js`：从 `app-version.json` 提取去重后的现役包 URL（4 个），并发 HEAD 探测节点 `x-cache-status` 与 Cloudflare `cf-cache-status`（HIT/STALE 计命中），并核对 `download.html` / `app-version.json` 链接切换状态（`switchOk`）。
  - `ai_runtime_monitor.js`：AI 运行时限流/冷却状态只读读取（不调用任何 AI 上游）。
  - `cloud_security_monitor.js`、`container_monitor.js`、`security_audit.js`、`health_score.js`：云安全、业务容器、安全审计与综合健康分计算。
  - `security_baseline_ledger.json`：安全基线台账数据（已做敏感脱敏）。
- `smoke-test.py`：只读冒烟测试脚本（19 项检查）。运行方式：
  ```bash
  python3 smoke-test.py
  ```
  期望输出 `SUMMARY: 19 passed, 0 failed`。
- `fonts/`：面板内嵌字体（4 个 `.woff2` 字体文件）。

## 配置与部署说明

生产运行依赖：
1. 本机 `node` 运行 `server.js`（仅依赖 Node 内置模块，无需 `npm install`；同目录需有 `faka_points.js`、`faka_coupons.js`，`lib/`、`fonts/` 子目录齐全）。
2. 通过环境变量或私有 `config.json` 配置监听地址端口、管理会话密钥、Cloudflare Zone/Token（查缓存与清缓存用，可选）等（**本仓库不含真实 `config.json` 与 `data/` 运行期状态文件**，请自行创建）。生产环境使用加密环境注入文件（参考 [../systemd-units/](../systemd-units/) 中 `ziwei-ops.service.d/` 配置）。
3. 证书路径、防火墙路径、数据库凭据（`FAKA_DB_*`）等均从环境变量读取，占位符需按你的自建环境填写。
