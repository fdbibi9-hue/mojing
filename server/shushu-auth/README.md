# shushu-auth — 认证、积分与邀请奖励服务（NestJS 11）

本目录是墨荆账号与积分后端服务的完整公开源码快照（NestJS 编译产物 `dist/` 与邮件模板 `src/mail/mail-templates/`），在生产中以 systemd 服务 `shushu-auth.service` 运行，监听 **`127.0.0.1:3100`**（仅回环），不直接暴露公网。

## 目录结构说明

- `dist/`：完整运行时编译产物（直接修改部署与 `node dist/main.js` 启动的就是这里的代码，因此仓库保留完整 `dist` 以保证克隆后无需编译即可运行）：
  - `dist/main.js`：Nest 启动入口（全局前缀 `/api`、URI 版本 `v1` → 本机接口前缀 `http://127.0.0.1:3100/api/v1`）。
  - `dist/auth/`：认证模块。
    - `auth.controller.js`：路由控制器（`@Controller({ path: 'auth', version: '1' })`）。
    - `auth.service.js`：注册、登录、刷新令牌、改密、邮箱验证核销与限流核心逻辑。
    - `captcha.util.js`：**算术人机验证模块**（HMAC-SHA256 签名 token，payload 含 `qid`/`exp`/`h`，5 分钟有效期，只存答案哈希不存明文答案）。
    - `captcha-patch.js` / `registration-patch.js`：早期补丁辅助模块（线上逻辑以 `auth.service.js` 内嵌实现为准）。
    - `dto/`：请求体 DTO（`auth-register-login.dto.js`、`auth-login.dto.js`、`password-reset-code.dto.js` 等）。
  - `dist/rewards/`：积分与邀请模块。
    - `rewards.controller.js`：`/api/v1/rewards/*`（JWT 守卫保护：summary、签到 `check-in`、流水 `ledger`、兑换 `redeem`、我的邀请 `referral` 等）。
    - `ReferralPublicController`（同文件）：`GET /api/v1/referrals/validate?code=...` 公开校验邀请码（无需登录）。
    - `rewards.service.js`：积分扣费与 9 折计算（`verified ? s.discount : 1`，默认 `discount=0.9`）。
    - `referral.service.js`：邀请奖励延后结算（`rewardOnEmailConfirmed` 按邮箱已验证判断 + `referralRewardedAt` 行锁幂等发放）。
    - `admin.controller.js`：后台管理接口（管理员角色守卫）。
  - `dist/mail/`：SMTP 邮件发送与 `dist/mail/mail-templates/` 邮件 HTML 模板。
  - `dist/config/`、`dist/session/`、`dist/user/`：配置加载、会话与刷新令牌、用户持久化。
- `src/mail/mail-templates/`：邮件模板源文件。
- `patches-reg-2210/`：2.2.10 注册与邮箱验证补丁归档及测试脚本 `test/test_auth_patch.js`（可直接用 `node patches-reg-2210/test/test_auth_patch.js` 运行离线测试；测试中的示例邀请码已替换为演示值 `DEMO_BOOTSTRAP_CODE_001`）。
- `rewards-settings.json`：积分单价、签到积分（1000）、验证邮箱折扣（0.9）、注册赠送积分（1000）、邀请奖励积分（1000）、音乐下载积分消耗与每日次数上限配置。
- `.env.example`：**脱敏示例环境变量模板**（所有密码/密钥以 `<FILL_VIA_ENV>` 占位）。

## 运行与配置

1. 安装依赖并配置环境（详见 [《服务端部署指南》](../../docs/服务端部署指南.md)）：
   ```bash
   cd server/shushu-auth
   cp .env.example .env
   # 编辑 .env 填入 PostgreSQL 连接、JWT_SECRET、SMTP_* 与 AUTH_CAPTCHA_SECRET 等真实值（切勿提交 .env）
   ```
2. 直接运行（保留的 `dist/` 开箱即用）：
   ```bash
   node dist/main.js
   ```
   或使用仓库自带的 systemd 单元：[../systemd-units/shushu-auth.service](../systemd-units/shushu-auth.service)（`EnvironmentFile=/opt/shushu-auth/.env`）。

## 核心 API 速查（本机直连前缀 `/api/v1`，经 Next 同源代理后前缀为 `/api/auth/v1`）

- `GET /auth/captcha`：获取算术人机验证题（每 IP 1 分钟 30 次限流）→ `{ token, question, expiresIn: 300 }`
- `POST /auth/email/register`：新流程提交 `{ email, password, inviteCode, captchaToken, captchaAnswer }`（不发注册邮件，成功 201 直接登录）；兼容旧流程传 `code`。
- `POST /auth/email/resend` + `POST /auth/email/confirm-code`：**「我的」邮箱验证码验证**（注意不是 `/email/send-code` 登录码接口；核销时强制校验与当前登录用户邮箱一致）。
- `POST /auth/email/login`、`POST /auth/email/code-login`、`POST /auth/refresh`、`GET /auth/me`、`PATCH /auth/me`、`POST /auth/logout`、`POST /auth/forgot/password`、`POST /auth/reset/password`、`POST /auth/reset/password-code`。

接口完整字段、状态码与错误码见 [《API接口说明》](../../docs/API接口说明.md)。
