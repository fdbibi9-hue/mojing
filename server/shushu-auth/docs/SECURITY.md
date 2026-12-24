# 安全清单

## 密钥

- `.env` 不提交版本库；仓库只保留 `.env.example`。
- `AUTH_JWT_SECRET`、`AUTH_REFRESH_SECRET`、`AUTH_FORGOT_SECRET`、`AUTH_CONFIRM_EMAIL_SECRET` 必须分别生成，不能复用，也不能使用示例值。
- 生成命令：`openssl rand -hex 48`。
- 生产环境使用密钥管理服务或至少 root-only 文件权限（`chmod 600 .env`）。

## 密码

- 使用 bcryptjs，数据库只保存哈希。
- 注册密码 8–72 位；72 位是 bcrypt 的输入上限，超过部分会被截断。
- 重置密码后删除该用户全部 session，旧 access/refresh token 失效。
- 不记录密码、hash、验证链接到日志。

## JWT

- access token：15 分钟。
- refresh token：30 天，落库 `session` 表，可撤销。
- refresh secret 独立；`POST /auth/logout` 删除当前 session。
- 生产必须 HTTPS；不要把 token 放进 URL 或日志。
- App 端建议 access token 只放内存，refresh token 放系统安全存储（Keychain / Keystore）。

## 邮箱验证

- 独立 secret，默认 24 小时。
- 只有验证成功才把用户状态从 inactive 改为 active。
- 登录会检查状态，未验证直接拒绝。
- 验证链接是 App deep link，不在后端渲染前端页面。
- 重发接口使用统一响应，避免枚举已注册邮箱。

## 密码重置

- 独立 secret，默认 30 分钟。
- secret 绑定当前密码哈希：密码一旦变更，旧链接立即失效。
- 重置成功删除全部 session。
- 邮件中的链接只包含 hash，不包含邮箱或密码。

## 邀请与积分

- 注册必须邀请码；首个账号使用 `BOOTSTRAP_INVITE_CODE`。
- 邀请奖励在邮箱验证成功后结算，不在注册时结算，防止空邮箱刷分。
- 邀请人和被邀请人加分、`referralRewardedAt`、邀请码 `usedCount` 在同一数据库事务中完成。
- 签到按 `Asia/Shanghai` 自然日去重，数据库唯一索引兜底。
- AI 扣分使用行锁 + 积分流水唯一索引；客户端传 `requestId` 可安全重试。
- 本地解读完全不进入扣分逻辑。

## 数据库

- `DATABASE_SYNCHRONIZE=false`，生产只允许迁移改表。
- PostgreSQL 只监听 `127.0.0.1` 或内网；不要把 5432 暴露公网。
- 最小权限账号：应用账号只需要目标库的 DML/DDL 权限；迁移可使用独立账号。
- 定期备份，至少保留 7 天；备份文件加密。

## 接口与网关

- 生产 `APP_CORS_ORIGINS` 填 App 实际来源，不要长期使用 `*`。
- 在 Nginx / API 网关对 `/auth/email/login`、`/auth/email/register`、`/auth/forgot/password` 做 IP 限流。
- 不要把 `/docs` 暴露到公网；必须暴露时加 Basic Auth 或仅内网。
- 不要把 `.mail-outbox` 放进 Web 根目录。
- 建议加 WAF、防撞库、异常登录告警；高风险时接入人机验证。

## 上线前检查

- [ ] `.env` 权限 600，四个 secret 均为随机值
- [ ] `BOOTSTRAP_INVITE_CODE` 已改为随机长码
- [ ] PostgreSQL 未监听公网
- [ ] HTTPS 已启用，CORS 已收紧
- [ ] 迁移已执行，`DATABASE_SYNCHRONIZE=false`
- [ ] 邮件 SPF/DKIM/DMARC 已配置
- [ ] `/docs` 未公开
- [ ] 备份与日志轮转已配置
