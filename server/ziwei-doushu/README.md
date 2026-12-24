# ziwei-doushu — Next.js 官网与 API 主站

本目录是墨荆主站 Web 与 API 服务的 Next.js（App Router）源码快照。生产环境由 systemd 单元 `ziwei.service` 运行，监听 **`127.0.0.1:3000`**（本机回环），前置由 nginx 与 Cloudflare 分发。

## 目录结构说明

- `app/`：Next.js 页面路由与后端 API Route Handlers。
  - `app/api/auth/[...path]/route.ts`：**认证同源代理**（转发 `/api/auth/v1/*` → `AUTH_SERVICE_URL`（默认 `http://127.0.0.1:3100`）的 `/api/v1/*`，自动把客户端 `x-auth-token` 转成 `Authorization: Bearer`）。
  - `app/api/interpret/`、`app/api/bazi/`、`app/api/vedic/`、`app/api/shushu/`、`app/api/heming/`、`app/api/local-insight/`：各术数体系 AI 流式解读与排盘接口（SSE）。含积分校验、模型权限分组、全站 1 分钟 60 次共享限流与 5 分钟冷却保护。
  - `app/api/models/route.ts`：返回当前账号可见模型清单（只含 id/名称/来源标签，绝不暴露 API Key；支持 `模型名|source` 复合 ID 与智能模式）。
  - `app/api/app/flutter-latest/route.ts`：安装包与资源版本检查接口（实时读取 `public/app-version.json`，`Cache-Control: no-store`），返回 `codeVersion`、`versionCode`、`apkUrl`（等于 `downloadPage` 下载页地址）、`downloadPage`、`notes` 与 4 包信息。客户端启动与「我的 → 软件与更新」读取它，点「前往下载」跳系统默认浏览器下载。
  - `app/api/app/res-update-report/`、`app/api/app/web-latest/`：资源热更遥测上报与网页版更新检查。
  - `app/api/purchase/`：内购套餐、下单（调 MPAY `MPAY_BASE`，默认 `http://127.0.0.1:18082`）、订单状态查询与支付回调 `/api/purchase/notify`。
  - `app/api/music/`：国风音乐搜索、流式播放签名与积分下载。
  - `app/api/cast-history/`、`app/api/knowledge/`、`app/api/v4/`：起课历史同步、知识库数据与 v4 查询。
- `components/`：React 组件（排盘盘面组件、解读面板 `ResultTabs.tsx`、模型选择器 `ModelPicker.tsx`、账号弹窗 `AccountModal.tsx`、下载与音乐组件等）。
- `lib/`：服务端与客户端共享核心逻辑：
  - `lib/ai/`：AI 提示词、模型分组与随机/静默切换调度、全站 60 次/分钟限流冷却器、积分守卫。
  - `lib/shushu/`、`lib/bazi/`、`lib/ziwei/`、`lib/vedic/` 等：各术数排盘计算库。
  - `lib/purchase/`：MPAY 下单封装与订单状态持久化（连接 PostgreSQL）。
  - `lib/remote/`、`lib/client/`：认证 token 存储与 API 客户端工具。
- `public/`：静态页面与配置（`index.html`、`download.html`、`app-version.json`、`fonts/`、`auth/` 等）。
  - **未包含在仓库中的内容**：安装包二进制（`.apk/.ipa/.zip` 在 GitHub Releases 发布）、`public/music/` 音频 MP3（体积大，部署时自行放入静态目录或由 CDN 提供）、`scripts/regression/` 回归测试脚本与名称含 `probe` 的测活脚本（遵循「零 AI 模型测活」项目原则不纳入公开仓）。
- `scripts/`：运维维护脚本（清理、缓存、数据核对与 GitHub 同步辅助等，不含模型测活脚本）。
- `middleware.ts`、`next.config.js`、`package.json`、`tsconfig.json`：Next 中间件与项目配置。

## 运行与配置

详见 [《服务端部署指南》](../../docs/服务端部署指南.md)。简要步骤：

```bash
cd server/ziwei-doushu
# 创建 .env.local，至少配置：
# AUTH_SERVICE_URL=http://127.0.0.1:3100
# DATABASE_URL / 数据库连接参数（供内购与查询使用）
# AI_SOURCES 与各上游 AI_BASE_URL_* / AI_API_KEY_*（按需）
npm ci
npm run build
npm start   # 监听 3000
```

生产环境变量通过 AES-256-CBC 加密的 `/etc/ziwei/env.enc` 与 `start-with-env.py` 在内存中解密注入（见 [../ops-scripts/README.md](../ops-scripts/README.md)），明文 `.env` 不留在仓库中。
