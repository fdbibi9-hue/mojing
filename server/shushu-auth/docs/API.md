# API 契约

Base URL：`http://127.0.0.1:3100/api/v1`

除特别说明外，请求和响应均为 `application/json`。需要登录的接口使用：

```http
Authorization: Bearer <access token>
```

错误响应统一为：

```json
{
  "statusCode": 422,
  "message": "...",
  "errors": { "field": "reason" }
}
```

## 1. 邀请码

### GET /referrals/validate

注册前校验邀请码，不需要登录。

Query：`code=SHU7K2M9Q`

成功：

```json
{ "valid": true, "code": "SHU7K2M9Q" }
```

失败：`422`，`errors.inviteCode = "invalidInviteCode"`。

## 2. 注册与邮箱

### POST /auth/email/register

```json
{
  "email": "alice@example.com",
  "password": "StrongPass123",
  "inviteCode": "SHUSHU2026",
  "firstName": "Alice",
  "lastName": "Zhang"
}
```

`firstName` / `lastName` 可省略。密码 8–72 位；邀请码必填且必须存在。

成功：`201`

```json
{
  "message": "verification_email_sent",
  "email": "alice@example.com"
}
```

此时账号 `status=inactive`，不能登录。邮件里的链接：

```text
shushu://email-confirm?hash=<jwt>
```

### POST /auth/email/resend

```json
{ "email": "alice@example.com" }
```

成功：`200`。无论邮箱是否存在都返回类似结果，避免枚举邮箱。

```json
{ "message": "verification_email_sent_if_needed" }
```

### POST /auth/email/confirm

```json
{ "hash": "<邮件中的 hash>" }
```

成功：`204`。验证成功后账号变为 active；若该用户是通过他人邀请码注册，此时给双方各加 100 分。

### POST /auth/email/login

```json
{
  "email": "alice@example.com",
  "password": "StrongPass123"
}
```

成功：`200`

```json
{
  "token": "<access jwt>",
  "refreshToken": "<refresh jwt>",
  "tokenExpires": 1767580000000,
  "user": {
    "id": 1,
    "email": "alice@example.com",
    "provider": "email",
    "firstName": "Alice",
    "lastName": "Zhang",
    "points": 110,
    "role": { "id": 2 },
    "status": { "id": 1 },
    "createdAt": "...",
    "updatedAt": "..."
  }
}
```

未验证邮箱：`422`，`errors.email = "emailNotConfirmed"`。密码错误：`422`，`errors.email/password = "incorrectEmailOrPassword"`。

### GET /auth/me

需要 access token。返回当前用户，包含 `points`。

### POST /auth/refresh

Header：`Authorization: Bearer <refreshToken>`。返回新的 access/refresh token。

### POST /auth/logout

需要 access token。删除当前 session。

## 3. 密码重置

### POST /auth/forgot/password

```json
{ "email": "alice@example.com" }
```

成功：`204`。邮件链接：

```text
shushu://reset-password?hash=<jwt>&expires=<timestamp>
```

### POST /auth/reset/password

```json
{
  "hash": "<邮件中的 hash>",
  "password": "NewStrongPass456"
}
```

成功：`204`。重置后该用户全部 session 被删除，旧密码立即失效。

## 4. 积分与签到

### GET /rewards

需要 access token。

```json
{
  "balance": 110,
  "todayCheckedIn": false,
  "pricing": { "local": 0, "quick": 5, "full": 10 },
  "checkinPoints": 30,
  "referralBonus": 100
}
```

### POST /rewards/check-in

需要 access token，无 body。

成功：`200`

```json
{
  "amount": 30,
  "balance": 140,
  "transactionId": 12,
  "date": "2026-12-04",
  "checkinPoints": 30
}
```

同一天重复签到：`409`，`errors.checkin = "alreadyCheckedIn"`。

### GET /rewards/ledger?limit=30

需要 access token。按时间倒序返回积分流水，`limit` 最大 100。

```json
[
  {
    "id": 12,
    "userId": 1,
    "amount": 30,
    "type": "checkin",
    "reference": "2026-12-04",
    "balanceAfter": 140,
    "metadata": { "date": "2026-12-04" },
    "createdAt": "..."
  }
]
```

`type`：`checkin`、`referral_bonus`、`ai_quick`、`ai_full`、`admin_adjustment`。

### POST /rewards/ai-interpret

需要 access token。

```json
{
  "mode": "quick",
  "requestId": "client-uuid-001"
}
```

`mode`：

| mode | 扣分 | 说明 |
|---|---:|---|
| `local` | 0 | 本地算法，不扣分、不产生流水 |
| `quick` | 5 | 快速 AI 解读 |
| `full` | 10 | 完整 AI 解读 |

成功：

```json
{
  "amount": -5,
  "balance": 135,
  "transactionId": 13,
  "mode": "quick",
  "cost": 5,
  "authorized": true
}
```

相同 `mode + requestId` 重复请求：

```json
{
  "amount": -5,
  "balance": 135,
  "transactionId": 13,
  "mode": "quick",
  "cost": 5,
  "alreadyProcessed": true,
  "authorized": true
}
```

余额不足：`402`，`errors.points = "insufficientPoints"`。

该接口只负责“授权 + 扣分”；App 拿到 `authorized=true` 的语义后，再调用现有 AI 解读接口。这样 AI 上游密钥不会进入认证服务。

### GET /rewards/referral

需要 access token。

```json
{
  "code": "SHU7K2M9Q",
  "usedCount": 2,
  "active": true,
  "bonus": 100
}
```

`usedCount` 只统计完成邮箱验证的邀请，代表成功推广人数。

## 5. 常见状态码

| 状态码 | 场景 |
|---|---|
| 200 | 查询/签到/扣分成功 |
| 201 | 注册成功，等待邮箱验证 |
| 204 | 验证、重置、退出成功 |
| 401 | 未带 token / token 失效 |
| 402 | 积分不足 |
| 409 | 今日已签到 |
| 422 | 参数校验失败、邀请码无效、邮箱未验证、密码错误 |
| 404 | hash 对应账号不存在或已处理 |
