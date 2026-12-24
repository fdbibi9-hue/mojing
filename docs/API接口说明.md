# API 接口说明（客户端 / 自建后端对接契约）

> 本文基于公开仓真实源码整理（NestJS `server/shushu-auth/dist/` 控制器与 DTO、Next.js `server/ziwei-doushu/app/api/` 路由与 Flutter 客户端 `lib/remote/` 调用代码），所有路径与字段均从代码核实。
>
> **客户端基址约定**：客户端所有联网请求都以 `MJ_API` 编译参数为根地址（`lib/core/api_config.dart` 中默认 `''` 空字符串），因此下表 URL 默认相对于 `${MJ_API}`；若使用同源网页端则直接相对当前域名。

---

## 目录

- [一、通用约定](#一通用约定)
- [二、认证服务接口（经 Next 同源代理 `/api/auth/v1/*`）](#二认证服务接口经-next-同源代理-apiauthv1)
  - [2.1 人机验证与注册（2.2.10 新流程）](#21-人机验证与注册2210-新流程)
  - [2.2 「我的」邮箱验证码验证](#22-我的邮箱验证码验证)
  - [2.3 登录、登出、令牌刷新与资料管理](#23-登录登出令牌刷新与资料管理)
  - [2.4 找回与重置密码](#24-找回与重置密码)
  - [2.5 积分、签到、兑换与邀请奖励](#25-积分签到兑换与邀请奖励)
- [三、主站业务接口（Next.js `/api/*`）](#三主站业务接口nextjs-api)
  - [3.1 模型列表与 AI 解读（SSE）](#31-模型列表与-ai-解读sse)
  - [3.2 排盘计算与辅助接口](#32-排盘计算与辅助接口)
  - [3.3 知识库、v4 数据与排盘历史](#33-知识库v4-数据与排盘历史)
  - [3.4 音乐接口](#34-音乐接口)
  - [3.5 内购下单、查询与支付回调](#35-内购下单查询与支付回调)
  - [3.6 版本检查与静态资源热更](#36-版本检查与静态资源热更)
- [四、运维面板接口（需管理员登录）](#四运维面板接口需管理员登录)
- [五、错误格式与常见错误码](#五错误格式与常见错误码)

---

## 一、通用约定

1. **数据格式**：请求与响应均为 `application/json`（SSE 流式接口除外），字符编码 UTF-8。
2. **鉴权头**：
   - Flutter 客户端在所有需要登录的请求中携带 **`x-auth-token: <accessToken>`**（定义在 `lib/remote/api_client.dart`）。
   - 同时兼容标准 **`Authorization: Bearer <accessToken>`**。
   - Next.js 同源认证代理 `app/api/auth/[...path]/route.ts` 会把 `/api/auth/v1/*` 转发到 `AUTH_SERVICE_URL`（默认 `http://127.0.0.1:3100`）的 `/api/v1/*`：
     - 自动去除重复的 `v1`（客户端请求 `/api/auth/v1/auth/me` → 后端收到 `http://127.0.0.1:3100/api/v1/auth/me`）；
     - 若请求头里没有 `Authorization` 但有 `x-auth-token`，自动补上 `Authorization: Bearer <token>`（因为 NestJS `AuthGuard('jwt')` 只识别 `Authorization` 头）。
3. **令牌结构**：登录/注册成功响应中包含 `token` 对象，内含 `accessToken`、`refreshToken`、`tokenExpires`（或过期时间字段，以 `LoginResponseDto` 实际序列化为准）。
4. **幂等约定**：AI 扣费类接口建议/默认携带 `x-request-id` 请求头（客户端自动生成 UUID），重试同一请求不会重复扣分。
5. **缓存策略**：动态接口统一返回 `Cache-Control: no-store` 或不经 CDN 缓存，确保积分、余额、版本号实时准确。

---

## 二、认证服务接口（经 Next 同源代理 `/api/auth/v1/*`）

> 直接本机调试 `shushu-auth`（不经过 Next 代理）时，等价前缀为 `http://127.0.0.1:3100/api/v1`，例如 `/api/v1/auth/captcha`。客户端统一使用带 `v1` 的同源路径 `/api/auth/v1/*`。

### 2.1 人机验证与注册（2.2.10 新流程）

#### 1) 获取注册人机验证题

- **方法 / 路径**：`GET /api/auth/v1/auth/captcha`
- **鉴权**：无需登录
- **限流**：同一客户端 IP **60 秒内最多 30 次**，超出返回 HTTP `429` 或 `400`（错误体 `errors.captcha = "captchaRateLimited"`）
- **响应 200**：

  ```json
  {
    "token": "<base64url(payload)>.<base64url(HMAC-SHA256签名)>",
    "question": "7 + 5 = ?",
    "expiresIn": 300
  }
  ```

- **机制说明**（源码 `dist/auth/captcha.util.js`）：
  - 题目为随机 2～19 整数加减法（减法保证被减数 ≥ 减数，答案为非负整数 0～38）。
  - `token` 由 `payloadB64` + `.` + `sig` 组成：`payload` 含题目 ID `qid`（12 字节随机数编码）、过期时间戳 `exp`（当前时间 + 5 分钟）和答案哈希 `h`（基于 `AUTH_CAPTCHA_SECRET` 对 `qid` 与正确答案计算的哈希）。
  - **答案不写进 token**（只存哈希），无法从 token 反推答案。

#### 2) 注册（新流程：免邮箱验证码；兼容旧流程）

- **方法 / 路径**：`POST /api/auth/v1/auth/email/register`
- **鉴权**：无需登录
- **成功状态码**：HTTP `201 Created`（注册成功并直接登录）
- **限流**：同一客户端 IP **10 分钟最多 15 次注册尝试**

**请求体（2.2.10 新流程，推荐）**：

```json
{
  "email": "user@example.com",
  "password": "YourStrongPassword123",
  "inviteCode": "YOUR_INVITECODE",
  "captchaToken": "<上一步接口返回的 token>",
  "captchaAnswer": "12"
}
```

可选字段：`firstName`（string|null）、`lastName`（string|null）。

**请求体（旧版客户端邮箱验证码兼容模式）**：

```json
{
  "email": "user@example.com",
  "password": "YourStrongPassword123",
  "code": "123456",
  "inviteCode": "YOUR_INVITECODE"
}
```

> 分支判断逻辑（`auth.service.js`）：只要请求里带了 `captchaToken` 或 `captchaAnswer`，就走新的人机验证注册路径（不发注册邮件）；若两者都没传而传了 `code`，则走旧的邮箱验证码验证注册路径，保障 2.2.9 及更早客户端可用。

**成功响应 201 示例结构**（用户字段 + 令牌对象）：

```json
{
  "token": {
    "accessToken": "<JWT access token>",
    "refreshToken": "<JWT refresh token>",
    "tokenExpires": 3600
  },
  "user": {
    "id": 123,
    "email": "user@example.com",
    "firstName": null,
    "lastName": null,
    "emailVerifiedAt": null,
    "points": 1000
  }
}
```

（注：`user` 实际字段由后端序列化决定，可能包含 `createdAt` 等，不含 `password` 哈希；积分默认 `rewards-settings.json` 的 `defaultPoints = 1000`。）

**注册成功时的服务端内部行为**：
- 校验 `captchaToken` HMAC 签名、过期时间（5 分钟）与答案哈希；将 `qid` 写入一次性防重放 Map（保留至过期时间），**同一道题第二次提交会被拒绝**。
- 校验 `inviteCode`（`inviteCodeService.validate`），绑定 `referredByUserId` 与 `referredByInviteCodeId`。
- 为新用户自动生成专属邀请码（`createForUser`）。
- 尝试结算邀请奖励 `referralService.rewardOnEmailConfirmed(user.id)`：新流程邮箱未验证，自动延后到「我的」邮箱验证完成时再结算。

**常见错误响应（HTTP 400，NestJS 错误体含 `message` 数组/对象与字段级 `errors`）**：

| 错误标识（位于 `errors.captchaToken` 或 message 文本中） | 含义与客户端处理 |
|---|---|
| `captchaRequired` | 缺少人机验证参数，请获取题目并提交答案 |
| `captchaExpired` | 题目已超过 5 分钟有效期，请刷新题目重答 |
| `captchaInvalid` | 答案错误或题目无效，请刷新题目重答 |
| `captchaRateLimited` | 出题或提交过于频繁，请稍后再试 |
| 邀请码无效 / 格式错误（`invalidInviteCode` 等映射） | 邀请码不存在、已禁用或格式不合法 |

---

### 2.2 「我的」邮箱验证码验证

> **易踩坑提醒（重要）**：代码里有两个不同的发码接口，用途完全不同！
> - **`POST /email/send-code`**：发的是**「邮箱验证码登录」**用的登录码（对应 `code-login`），**不能**拿来验证邮箱绑定！
> - **`POST /email/resend`**：发的是**「邮箱归属验证」**用的验证码（`purpose = verify` 或 `register`），与下面的 `confirm-code` 核销逻辑严格配对，**「我的」页面必须调这一个**。

#### 1) 发送邮箱验证验证码（我的页）

- **方法 / 路径**：`POST /api/auth/v1/auth/email/resend`
- **鉴权**：建议携带登录态 `x-auth-token`（接口同时接收 `Request` 获取客户端 IP 做发信限流）
- **请求体**：

  ```json
  { "email": "user@example.com" }
  ```

- **成功响应 200**：通用成功提示 JSON（如 `{ "message": "..." }`）。
- **限流**：发信类接口共享 IP 限流（每分钟每 IP 最多 6 次发信请求）。

#### 2) 提交邮箱验证码完成验证

- **方法 / 路径**：`POST /api/auth/v1/auth/email/confirm-code`
- **鉴权**：需要登录（携带 `x-auth-token`；服务端从 `Request` 中取出当前登录用户身份做**本人邮箱归属校验**）
- **请求体**：

  ```json
  {
    "email": "user@example.com",
    "code": "123456"
  }
  ```

- **成功响应 200**：返回确认成功消息；此时数据库中该用户 `emailVerifiedAt` 字段落库更新为非空时间戳。

- **服务端副作用（核心业务规则）**：
  1. **本人邮箱归属保护**：强制比对提交的 `email` 与当前登录账号绑定的 `email`，不一致直接拒绝（防止验证别人的邮箱）。
  2. **触发邀请奖励结算**：调用 `referralService.rewardOnEmailConfirmed(currentUserId)` —— 如果该用户是通过邀请码注册且邀请人奖励还未发放（`referralRewardedAt` 为空），此时立即发放邀请奖励给邀请人，使用行锁 + `referralRewardedAt` 标记保证并发/重复调用绝不重复发奖。
  3. **AI 积分 9 折生效**：后续积分扣费 `rewards.service.costFor(mode, system, verified)` 中的 `verified` 变为 `true`，使用 `rewards-settings.json` 的 `discount`（默认 `0.9`）系数。

---

### 2.3 登录、登出、令牌刷新与资料管理

以下控制器均位于 `dist/auth/auth.controller.js`（NestJS `@Controller({ path: 'auth', version: '1' })`）：

| 方法 | 路径（`/api/auth/v1` 前缀下） | 鉴权 | 请求体 / 说明 |
|---|---|---|---|
| POST | `/auth/email/login` | 公开 | `{ "email": "...", "password": "..." }` → 返回 `token` + `user` |
| POST | `/auth/email/send-code` | 公开 | `{ "email": "..." }` → 发送**邮箱登录验证码**（非邮箱绑定验证码） |
| POST | `/auth/email/code-login` | 公开 | `{ "email": "...", "code": "123456" }` → 邮箱验证码登录，返回 `token` + `user` |
| POST | `/auth/refresh` | `jwt-refresh` Guard（用 refreshToken 作 Bearer 或刷新参数） | 用刷新令牌换取新 `accessToken` / `refreshToken`（`RefreshResponseDto`） |
| POST | `/auth/logout` | `jwt` Guard | 无 body，退出当前会话并吊销刷新令牌 |
| GET | `/auth/me` | `jwt` Guard | 无 body，返回当前登录用户对象（含 `email`、`emailVerifiedAt`、积分等） |
| PATCH | `/auth/me` | `jwt` Guard | `{ "firstName": "...", "lastName": "...", "photo": ..., "email": "...", "oldPassword": "...", "password": "..." }`（改资料/改密码，改密码需验证 `oldPassword`；修改邮箱会触发新邮箱验证流程） |
| DELETE | `/auth/me` | `jwt` Guard | 注销/删除当前账号 |

此外还提供链接哈希方式确认邮箱接口（兼容邮件点击链接流程）：
- `POST /api/auth/v1/auth/email/confirm`（body `{ "hash": "<签名哈希>" }`，HTTP `204 No Content`）
- `POST /api/auth/v1/auth/email/confirm/new`（body `{ "hash": "<hash>" }`，用于换绑新邮箱确认）

---

### 2.4 找回与重置密码

| 方法 | 路径 | 鉴权 | 请求体与说明 |
|---|---|---|---|
| POST | `/api/auth/v1/auth/forgot/password` | 公开 | `{ "email": "..." }` 发送密码重置邮件（含重置链接哈希） |
| POST | `/api/auth/v1/auth/reset/password` | 公开 | `{ "hash": "<邮件链接中的hash>", "password": "新密码" }` 重置密码 |
| POST | `/api/auth/v1/auth/reset/password-code` | 公开 | `{ "email": "...", "code": "123456", "password": "新密码" }` 直接用邮箱验证码 + 新密码重置（客户端 `AuthApi.resetPasswordCode` 使用此接口） |

---

### 2.5 积分、签到、兑换与邀请奖励

积分主控制器 `RewardsController` 前缀：`@Controller({ path: 'rewards', version: '1' })`，**整类受 JWT 守卫保护**，客户端调用都需带 `x-auth-token`。

| 方法 | 同源路径（`/api/auth/v1` 前缀） | 说明与响应 |
|---|---|---|
| GET | `/rewards` | 获取我的积分总览 `summary`：当前可用积分、`emailVerified` 状态（`!!user.emailVerifiedAt`）、今日是否已签到、邀请/奖励配置摘要等 |
| POST | `/rewards/check-in` | 每日签到 `checkIn`：成功增加 `checkin` 配置积分（默认 1000）并写积分流水，返回本次变动结果；当日重复签到按服务端规则提示已签到 |
| GET | `/rewards/ledger?limit=50` | 查询积分流水 `ledger`（`limit` 为查询参数，默认按服务端限制条数），返回 `PointTransactionEntity[]` 数组（含变动金额、原因类型、时间等） |
| POST | `/rewards/ai-interpret` | 服务端积分账户扣费入口（供受信服务端模块/扣费调用使用，字段见 `AiInterpretDto`） |
| POST | `/rewards/music-download` | 音乐积分下载扣费 `musicDownload`（默认 `musicDownloadCost` 1000 积分、每日上限 `musicDownloadDailyLimit` 1 次） |
| POST | `/rewards/redeem` | 卡密/兑换码兑换积分 `redeem`，请求体含兑换码字段（`RedeemCodeDto`），成功返回积分入账结果 |
| GET | `/rewards/referral` | 获取我的邀请信息 `myReferral`：我的专属邀请码、已邀请人数、累计获得的邀请奖励与待结算记录 |

邀请码公开校验控制器 `ReferralPublicController` 前缀：`@Controller({ path: 'referrals', version: '1' })`：

- **`GET /api/auth/v1/referrals/validate?code=邀请码`**
  - **无需登录**（无 `UseGuards`），用于注册页输入邀请码时实时校验。
  - 邀请码有效时返回 HTTP `200`：
    ```json
    { "valid": true, "code": "SHUSHU2026" }
    ```
    （其中 `code` 为服务端规范化后的邀请码字符串，示例 `SHUSHU2026` 来自源码 Swagger `@ApiQuery` 文档示例。）
  - 邀请码无效时由 `inviteCodeService.validate` 抛出对应 HTTP `400` 错误（返回体含错误码/原因说明）。

后台兑换码与积分管理接口（`dist/rewards/admin.controller.js`，仅管理员角色可用，普通用户不要调用）：
- 统计 `stats`、用户列表 `users`（分页 `limit`/`offset`/搜索 `q`）、管理员调整积分 `adjustPoints`（`AdjustPointsDto`）、批量生成兑换码 `createCodes`（`CreateRedemptionCodesDto`）、列出兑换码 `codes`、启用/停用兑换码 `setCodeActive`。

---

## 三、主站业务接口（Next.js `/api/*`）

以下接口全部实现在 `server/ziwei-doushu/app/api/` 下（HTTP 方法直接从各 `route.ts` 的 `export async function GET/POST...` 核实）：

### 3.1 模型列表与 AI 解读（SSE）

#### 1) 获取模型列表

`GET /api/models`（可选请求头 `x-auth-token: <JWT>`；服务端读取该请求头去认证服务换取 `userId` 后查询 `modelGroups`）

- 只读本地配置与账号群组（群组查库缓存 5 秒、token 缓存 60 秒），**不调用任何 AI 上游**，响应头 `Cache-Control: no-store`。
- 模型按当前账号所属群组过滤：当前线上所有用户与新注册用户默认群组为 `['deepseek']`；未携带 `x-auth-token` 或 token 失效时也按 `['deepseek']` 返回。
- 当前默认 DeepSeek 组响应示例（结构说明）：

```json
{
  "models": [
    { "id": "__smart__", "label": "智能", "hint": "按评分自动排序 · 失败换下一个", "smart": true },
    { "id": "deepseek-v4-1-flash-1017|coarena", "label": "DeepSeek V4.1 Flash 1017", "hint": "Coarena" },
    { "id": "deepseek-flash|sensenova", "label": "DeepSeek V4.1 Flash 0731", "hint": "商汤" },
    { "id": "opencode-zen-free/deepseek-v4.1-flash-free|opencode", "label": "DeepSeek V4.1 Flash 1214", "hint": "OpenCode 免费" }
  ],
  "vision": [
    { "id": "__vision_smart__", "label": "智能", "hint": "按群组内固定顺序 · 自动换源", "smart": true },
    { "id": "opencode-zen-free/deepseek-v4.1-flash-free|opencode", "label": "DeepSeek V4.1 Flash 1214", "hint": "OpenCode 免费" }
  ]
}
```

- 当管理员为账号开通更多模型群组后，`models` 会额外返回对应群组的固定文字模型（全部 22 个固定模型见 `docs/模型群组与套餐定价说明.md`），例如千问组包含 `Qwen 4 Max`（`qwen4-max|antdigital`）和 `Qwen 3.8 27B`，Kimi 组包含 `Kimi K3.1 Pro`，MiniMax 组包含 `MiniMax M4`，GLM 组包含 `GLM 5.4`。
- 智能项 `__smart__` 仅在所属群组解析出可用文字模型时出现，`vision` 按视觉候选池与群组过滤（非空时前置 `__vision_smart__`）。
- 调用 AI 解读接口时可传复合 `id`（如 `kimi-k3.1-pro|antdigital`）或智能标识；服务端按账号群组过滤拦截非所属群组模型。

#### 2) AI 解读接口总表（全部 POST，SSE 流式返回）

| 接口路径 | 方法 | 用途 |
|---|---|---|
| `/api/interpret` | POST | 紫微斗数主解读（配合模型 ID、档位 mode、盘面数据） |
| `/api/bazi/interpret` | POST | 子平八字 AI 解读 |
| `/api/vedic/interpret` | POST | 吠陀占星 AI 解读 |
| `/api/shushu/interpret` | POST | 综合二十余门术数 AI 解读 |
| `/api/shushu/ziwei-buqua` | POST | 紫微卜卦专项解读 |
| `/api/heming` | POST | 双人合盘解读 |
| `/api/local-insight` | POST | 本地规则/模板解读辅助（`local` 档 0 积分） |

- **客户端请求头**：`x-auth-token`（登录态）、`Content-Type: application/json`、`x-request-id`（幂等键，强烈建议携带）。
- **主要业务规则**（源码 `lib/api/points-guard.ts` 与 `lib/ai/*`）：
  - 校验账号模型分组权限（无权限返回 403）。
  - 全站共享频率保护：**1 分钟内最多 60 次 AI 请求**，超出后进入 **5 分钟冷却休息期**，冷却期间返回限流提示且**不扣积分**。
  - 根据用户 `emailVerifiedAt` 判断 `verified` 标志，在积分扣费时应用 `discount = 0.9` 的 9 折系数。
  - 按文字模型池随机/智能策略选择上游；遇到上游 429/超时自动静默切换下一个模型；**纯文字解读不会选用 `isImageOnlyModel` 判定的视觉模型**（视觉模型仅用于手相、面相图像解读）。
- **响应形式**：`text/event-stream`（SSE）流式事件块（或 JSON 错误响应，当非流式失败且状态码非 200 时）。客户端 `lib/remote/ai_api.dart` 逐行解析 SSE `data:` 块，提取增量文本渲染到解读面板，并在结束时展示完整结果。进度状态（阶段、已等待秒数、预计剩余）由客户端结合事件块计算展示。

### 3.2 排盘计算与辅助接口

虽然客户端 `lib/engine/` 已内置全部本地排盘引擎（离线可用），服务端也保留以下计算与反推接口供网页端或辅助校验调用：

| 路径 | 方法 | 说明 |
|---|---|---|
| `/api/shushu/calc` | POST | 服务端术数排盘计算 |
| `/api/bazi` | POST | 服务端八字排盘计算 |
| `/api/vedic` | POST | 服务端吠陀星盘计算 |
| `/api/bazi-reverse` | POST | 八字反推（给定年份/事件反推时辰） |

### 3.3 知识库、v4 数据与排盘历史

| 路径 | 方法 | 说明 |
|---|---|---|
| `/api/knowledge/dataset` | GET | 获取知识库/资料集内容（查询参数指定资料 `name` 等，具体见 `app/api/knowledge/dataset/route.ts`） |
| `/api/v4/lookup` | GET | v4.0 知识/命盘规则查询接口 |
| `/api/cast-history` | GET / POST | 云端起课历史同步（`GET` 拉取列表，`POST` 保存/同步记录；内部通过 `AUTH_SERVICE_URL` 校验用户登录态） |

### 3.4 音乐接口

| 路径 | 方法 | 说明 |
|---|---|---|
| `/api/music/search` | GET | 搜索国风音乐曲目（查询参数关键字等；受 `music-guard.ts` 来源与频率保护） |
| `/api/music/url` | GET | 获取试听播放地址（带签名 token） |
| `/api/music/stream` | GET | 音乐流式播放代理（防盗链，带时效签名参数） |
| `/api/music/cache` | GET | 查询或获取缓存曲目信息 |
| `/api/music/download` | POST | 积分下载音乐（需要登录，对接积分扣费 `musicDownloadCost` 与每日上限 `musicDownloadDailyLimit`） |

### 3.5 内购下单、查询与支付回调

实现在 `app/api/purchase/` 与 `lib/purchase/mpay.ts`：

| 路径 | 方法 | 鉴权 | 说明 |
|---|---|---|---|
| `/api/purchase/packages` | GET | 公开/登录 | 获取积分充值套餐列表 |
| `/api/purchase/order` | POST | 需登录（带 `x-auth-token`） | 创建充值订单：Next 服务端向 MPAY（`MPAY_BASE`，默认 `http://127.0.0.1:18082`）发起下单，提取真实客户端 IP（`x-forwarded-for` / `x-real-ip`）传给支付通道，返回订单号与收银台支付 URL（内网 URL 会自动改写为外网收款域名），客户端用系统默认浏览器打开支付 |
| `/api/purchase/status` | GET | 需登录 | 查询指定订单支付状态与到账情况（客户端支付后返回 App 轮询核对） |
| `/api/purchase/notify` | GET / POST | 支付通道服务器回调（签名校验） | 接收 MPAY 异步通知，验签并幂等入账积分（**客户端不要手动调用此接口伪造支付**） |
| `/api/purchase/return` | GET | 公开 | 支付完成后的同步页面跳转地址 |

### 3.6 版本检查与静态资源热更

#### 1) 安装包与资源版本检查

- **`GET /api/app/flutter-latest`**
- **实现**：`app/api/app/flutter-latest/route.ts`（`Cache-Control: no-store`）
- **响应 200 JSON 示例（对应 2.2.10 线上真实结构）**：

  ```json
  {
    "codeVersion": "2.2.10",
    "versionCode": 2000030,
    "resourceVersion": "",
    "apkUrl": "https://shushu.cyou/download.html",
    "downloadPage": "https://shushu.cyou/download.html",
    "apkUrlArm64": "https://cdn.shushu.cyou/.../mojing-2.2.10-arm64.apk",
    "apkSizeArm64": "30673948",
    "apkSha256Arm64": "405ab69029d79ef185c7cead9dc00bb959d349bd6e90073a92a74fc5f1965906",
    "apkSize": "30673948",
    "apkSha256": "405ab69029d79ef185c7cead9dc00bb959d349bd6e90073a92a74fc5f1965906",
    "notes": "本次更新内容说明...",
    "packUrl": "",
    "packSize": 0,
    "packSha256": ""
  }
  ```

- **字段约定**：
  - `versionCode` 与 `codeVersion`：客户端读取并与本地 `kAppBuildNumber` 对比决定是否弹更新弹窗。
  - `apkUrl` 与 `downloadPage`：客户端「前往下载」打开的目标（2.2.10 起统一为 `downloadPage` 下载页 URL，实现跳系统浏览器下载）。
  - `resourceVersion` / `packUrl` 等：当 `public/res/latest.json` 存在时合并其中的资源热更信息，否则 `resourceVersion` 为空字符串（客户端跳过资源热更）。

- **`GET /api/app/web-latest`**：网页版最新版本信息检查（供网页端 `WebHotUpdate` 提示刷新）。
- **`GET /app-version.json`**：直接静态访问版本配置文件（与 `flutter-latest` 同源数据）。
- **`POST /api/app/res-update-report`**：客户端上报静态资源热更新执行结果（成功、失败原因码、回滚/重置等遥测事件，供统计热更健康度）。
- **`GET /res/v2/manifest.json`**：静态资源热更新清单（非 `app/api` 路由，由 `public/res/v2/` 或 nginx 静态目录提供）。

---

## 四、运维面板接口（需管理员登录）

基础前缀 `/ops/api/*`。先调用 `POST /ops/api/login`（JSON `{"pin": "<管理员PIN>"}`）获取 HttpOnly 会话 Cookie；未登录访问任意业务接口均返回 **HTTP 401**。所有只读检查接口**不发测试邮件、不做模型测活**。

当前运维面板版本：**v2.6.4（`2000064`）**。公开只读文件：
- `GET /ops/ops-version.json`：返回面板自身版本清单（`versionName: "2.6.4"`、`versionCode: 2000064`、`notes` 更新说明）。

登录后可用的核心接口：

| 接口 | 方法与说明 | 关键参数与返回字段 |
|---|---|---|
| `/ops/api/overview` | `GET` 总览巡检 | 核心服务、内存、磁盘、容器、数据节点、CDN 边缘节点、证书、SSH、防火墙、DDNS、备份点 |
| `/ops/api/cdn` | `GET` CDN 安装包缓存检查（支持 `?refresh=1`） | `ok`、`packageTotal`（现役 4 包为 4）、`hitCount`（全命中为 4）、`switchOk`（下载页与清单链接均指向 CDN 且无旧主站直链） |
| `/ops/api/release/check` | `GET` 安装包发布完整性自检 | `ok`（全过为 `true`）、`items[]`（每项 `id`/`label`/`ok`/`detail`） |
| `/ops/api/auth-policy` | `GET` 注册/邮箱验证策略与平台矩阵只读核对 | `ok`、`serviceActive`、`registration`（`captchaPatchLive`、`codeOptionalPatch`、`emailCodeAtRegister: false`）、`emailVerify.ownEmailGuard`、`appVersion`（`versionName: "2.3.0"`、`versionCode: 2000031`、`platformMatrix.ok: true`）、`webFrontend`（`versionTag: "V1.0.19"`、`registerNoEmailCode: true`） |
| `/ops/api/model-groups` | `GET` 模型群组定义、映射与全部用户群组（30s 缓存） | `groups`（**11 个** 含 `id`/`name`）、`modelGroups`、`models`、`users`（每个用户含 `groups`） |
| `/ops/api/model-groups/save` | `POST` 保存全局显式模型→群组映射 | 写入 `data/model-groups.json`，主站按 `mtime` 热读生效 |
| `/ops/api/model-groups/user` | `POST` 修改单个用户模型群组 | 请求体 `{userId: <正整数>, groups: [...]}`；群组须属于 11 个合法群组 ID，空数组返回 HTTP 400（`至少选择一个模型群组`） |
| `/ops/api/model-groups/users/batch` | `POST` 批量增删改用户模型群组 | 请求体 `{mode: "add"/"remove"/"replace", userIds: [...], groups: [...]}`（`userIds` 单次上限 500）；批量移除导致某用户群组清空时跳过该用户并记入 `skipped` |
| `/ops/api/alerts` | `GET` 当前活跃告警与历史记录（支持 `?refresh=1`） | `active`（全部正常时为空数组 `[]`）、`history`（含已恢复的告警记录） |
| `/ops/api/health` | `GET` 运维面板健康分与检查明细 | `score` 及检查项数组 |

## 五、错误格式与常见错误码

### 1. 通用 HTTP 状态码

| 状态码 | 含义与处理建议 |
|---|---|
| `200` / `201` | 成功（注册成功为 `201`） |
| `204` | 成功但无响应体（如链接哈希确认邮箱成功） |
| `400` | 参数校验失败（邮箱格式不对、密码强度不足、邀请码无效、人机验证答案错误/过期等）；查看返回 JSON 中的 `message` 和 `errors` 字段 |
| `401` | 未登录、令牌过期/无效，或访问受保护的运维接口未登录；客户端应触发 refresh 令牌刷新或跳登录页 |
| `403` | 已登录但无权限（例如账号分组无权使用该模型、非管理员调后台管理接口） |
| `404` | 接口或资源不存在 |
| `409` | 冲突（如邮箱已被注册、重复签到等，具体看后端返回） |
| `410` | 请求的是已退役的历史安装包（2.2.10 起旧包与 32 位/旧系统变体固定返回 410） |
| `429` | 触发频率限制（人机验证请求过频、邮件发信过频、AI 1 分钟 60 次全站限流冷却中）；客户端按提示冷却后再试，冷却期不扣积分 |
| `500` | 服务端内部异常；客户端展示友好兜底文案并支持重试 |
| `503` | 依赖服务暂不可用（如 `shushu-auth` 未响应时 Next 认证代理返回 `{"message":"认证服务暂时不可用"}`） |

### 2. 客户端错误码映射（参考 `lib/remote/auth_api.dart`）

Flutter 客户端 `lib/remote/auth_api.dart` 内建有错误文本规范化映射，把服务端英文消息或 `errors` 字段键值映射为统一错误码（例如 `captchaRateLimited`、`captchaRequired`、`captchaExpired`、`captchaInvalid`、`invalidInviteCode` 等），再翻译为面向普通用户的中文提示文案（如「人机验证答案不正确，请重新作答」「验证题目已过期，请点击换一题」「邀请码无效，请核对后重试」）。自建后端时保持第二节列出的 `errors` 字段键名不变，客户端即可无缝显示准确的中文提示。
