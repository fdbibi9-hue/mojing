# 墨荆（Mojing）

<img src="assets/brand/app_icon.png" width="100" alt="墨荆应用图标">

墨荆是一款帮助你学习和使用中华传统术数的应用，支持安卓手机、苹果手机、Windows 电脑和苹果电脑。

这个仓库公开了墨荆的程序代码，包括手机和电脑应用，以及网站后台。公开的内容已经去掉了密码、密钥和服务器地址。代码可以用于个人学习和非商业使用，禁止商用，详见 [使用许可](LICENSE)。

## 下载与安装

安卓与 iOS 16 最新版见官网下载页：[墨荆官网下载页](https://shushu.cyou/download.html)。

| 设备 | 下载说明 |
|---|---|
| 安卓手机 | 安卓与 iOS 16 最新版见官网下载页 |
| 苹果手机（iOS 16 及以上） | 安卓与 iOS 16 最新版见官网下载页。安装包未签名，不能直接安装，需要用 AltStore、Sideloadly 等免费工具自行安装到手机上 |
| 苹果手机（iOS 26 及以上专用旧包） | 仍为 2.3.0，可在官网下载页下载，同样需要自行安装 |
| Windows 电脑 | 仍为 2.3.0，暂时停止更新，可继续下载使用 |
| 苹果电脑（macOS） | 仍为 2.3.0，暂时停止更新，可继续下载使用 |

苹果设备的安装包可能还有问题，使用中遇到问题可以联系客服。

## 能做什么

- 不联网也能排盘，例如紫微斗数、八字和合盘。
- 联网后可以使用智能解读、国风音乐等功能。
- 知识库收录了 **33 个体系**的资料，可以查古籍原典和各类学习内容。

## 积分怎么算

**1 元 = 100 积分**。排盘和手机上的本地解读免费。

| 项目 | 积分 |
|---|---:|
| 快速解读 | 300（验证邮箱后 270） |
| 完整解读 | 900（验证邮箱后 810） |
| 音乐搜索 | 300 |
| 新用户注册 | 赠送 600 |
| 网站或 App 每日签到 | 每天 100 |
| QQ 每日签到 | 每天 100；连续签满 7 天，当天多给 100，一周共 800 |
| 邀请好友 | 双方各得 200 |

网站、App 和 QQ 每天可以各签到一次。

充值：10 元得 1000 积分，30 元得 3000 积分，68 元得 7200 积分，128 元得 14000 积分。实际价格以应用内显示为准。

## 联系我们

- 官网下载页：<https://shushu.cyou/download.html>
- 客服邮箱：support@shushu.cyou
- 官方 QQ：2629932694
- 官方 QQ 群：586147774
- 更新内容见 [更新记录](CHANGELOG.md)。

## 代码放在哪里

| 文件夹 | 内容 |
|---|---|
| [lib](lib/) | 手机和电脑应用的主要代码 |
| [android](android/)、[ios](ios/)、[windows](windows/)、[macos](macos/) | 各个平台专用的代码 |
| [server](server/) | 网站后台代码 |
| [assets](assets/) | 图片、字体和内置资料 |
| [docs](docs/) | 更详细的说明文档 |

## 更多说明

| 文档 | 内容 |
|---|---|
| [功能介绍](docs/功能特性.md) | 应用有哪些功能 |
| [开发与构建](docs/开发与构建.md) | 如何自己运行和生成安装包 |
| [客户端结构](docs/架构说明.md) | 应用代码的组织方式 |
| [模型与价格](docs/模型群组与套餐定价说明.md) | 可用模型及套餐 |
| [网站后台部署](docs/服务端部署指南.md) | 如何自己搭建网站后台 |
| [接口说明](docs/API接口说明.md) | 应用和网站后台之间如何传递信息 |
| [资源更新](docs/热更新.md) | 图片等资料如何在线更新 |
| [安全与脱敏](docs/安全与脱敏说明.md) | 公开代码时隐藏了哪些信息 |
| [网站后台目录](server/README.md) | 网站后台各个文件夹的用途 |

部分较早的详细文档可能还保留着以前的版本或价格，请以本页、官网下载页和应用内显示为准。

<details>
<summary>自己运行代码（给开发者看）</summary>

### 1. 环境要求

| 工具 | 版本要求（来自工程配置） |
|---|---|
| Flutter | ≥ 3.50（`pubspec.yaml` 约束） |
| Dart SDK | ≥ 3.14.0 且 < 4.0.0 |
| JDK | 17（`JavaVersion.VERSION_17` / `JvmTarget.JVM_17`） |
| Android Gradle Plugin / Kotlin / Gradle | AGP `9.3.1` / Kotlin `2.4.20` / Gradle `9.5.0` |
| Xcode（仅 iOS / macOS） | 需在 macOS 构建，建议使用支持 iOS 26 / macOS 26 的 Xcode 版本 |
| Visual Studio（仅 Windows） | Visual Studio 2022（含「使用 C++ 的桌面开发」工作负载） |
| Rust（可选） | 仅在重新编译热更新 FFI 动态库或 `mojing-res` 打包工具时需要 |

### 2. 运行与测试

```bash
# 1. 拉取依赖（含本地 packages/）
flutter pub get

# 2. 静态检查与全部测试（含排盘黄金样本对拍、分层架构守卫）
flutter analyze
flutter test

# 3. 本地运行（需指定你自己的后端地址才能使用联网功能）
flutter run --dart-define=MJ_API=https://your-backend.example
```

> **关于 `MJ_API`**：`lib/core/api_config.dart` 中定义为 `const String mjApiBase = String.fromEnvironment('MJ_API', defaultValue: '');`。
> - 默认值为空字符串，公开仓不内置任何私有后端地址。
> - 未配置 `MJ_API` 时，**排盘等本地离线功能全部正常可用**；涉及账户、AI、音乐、内购的联网功能会明确提示「后端地址未配置」，不会向任何第三方发送数据。

### 3. 生成各平台安装包

```bash
# Android 64 位全特效版（arm64-v8a）
flutter build apk --release --target-platform android-arm64 \
  --obfuscate --split-debug-info=build/symbols \
  --dart-define=MJ_NO_EFFECTS=false \
  --dart-define=MJ_API=https://your-backend.example

# iOS（macOS + Xcode 环境执行；未配置 Apple 开发者证书时可加 --no-codesign）
flutter build ipa --release --no-codesign --dart-define=MJ_NO_EFFECTS=false --dart-define=MJ_API=https://your-backend.example

# macOS（macOS + Xcode 环境执行）
flutter build macos --release --dart-define=MJ_NO_EFFECTS=false --dart-define=MJ_API=https://your-backend.example

# Windows（Windows + Visual Studio 2022 环境执行）
flutter build windows --release --dart-define=MJ_NO_EFFECTS=false --dart-define=MJ_API=https://your-backend.example
```

完整的签名配置（`key.properties`、证书指纹核对）、低内存构建注意事项与 CI 构建方法见 [`docs/开发与构建.md`](docs/开发与构建.md)。

## 六、服务端快速开始

`server/` 下的服务端代码是生产系统真实代码经脱敏后的完整快照，适用于自建一套兼容墨荆客户端的后端。

核心服务与默认监听端口：

| 服务 | 目录 | 技术栈 | 默认监听 | 作用 |
|---|---|---|---|---|
| 官网与 API 主站（`ziwei-doushu`） | `server/ziwei-doushu/` | Next.js（Node.js） | `127.0.0.1:3000` | 官网、下载页、排盘计算、AI 流式解读、音乐、内购下单与回调、认证反向代理 |
| 认证与积分服务（`shushu-auth`） | `server/shushu-auth/` | NestJS（Node.js） | `127.0.0.1:3100` | 注册/登录/JWT 会话、人机验证、邮箱验证、积分/签到/兑换码/邀请奖励 |
| 运维面板（`ziwei-ops`） | `server/ziwei-ops/` | Node.js 原生 HTTP | 自定义绑定端口（示例内网 `:32190`） | 服务健康、证书、备份、CDN 缓存命中率与安装包矩阵自检（需登录保护） |
| 发卡与收银台（`faka-stack`） | `server/faka-stack/` | PHP（acg-faka）+ MPAY + Docker Compose | `127.0.0.1:18081`（发卡）、`127.0.0.1:18082`（收银台） | 积分卡密生成/发卡、支付通道回调与收银台页面 |

最小部署顺序（详细命令、环境变量清单和 nginx 反代规则见 [`docs/服务端部署指南.md`](docs/服务端部署指南.md)）：

1. **准备数据库与缓存**：部署 PostgreSQL（供 `shushu-auth` 使用，数据库名默认 `shushu_auth`）、MySQL/MariaDB 与 Redis（供 Next.js 购买模块/缓存和发卡/收银台使用）。
2. **启动 `shushu-auth`**：复制 `server/shushu-auth/.env.example` 为 `.env`，填写数据库密码、JWT 密钥、`AUTH_CAPTCHA_SECRET`（人机验证 HMAC 密钥）、`BOOTSTRAP_INVITE_CODE`（引导邀请码）与 SMTP 参数；仓库已包含完整 `dist/` 编译产物，直接执行 `npm install --omit=dev` 后 `node dist/main.js` 即可启动（也可修改 `src/` 源码后 `npm run build` 重编译）。
3. **启动 Next.js 主站**：进入 `server/ziwei-doushu/`，配置 `AUTH_SERVICE_URL=http://127.0.0.1:3100` 与模型上游环境变量（如 `AI_SOURCES`），执行 `npm ci && npm run build && npm start`（默认 3000 端口）。
4. **配置 nginx 与 HTTPS**：参考 `server/nginx-conf/` 将域名 443 反代到 `127.0.0.1:3000`，确保 `/api/auth/v1/*` 正常由 Next 路由代理到 `shushu-auth`（Next 内部已完成 `x-auth-token` → `Authorization: Bearer` 转换）。
5. **按需部署附加组件**：发卡与收银台（`faka-stack`，`docker compose up -d` 前填写 `.env` 中的密码，Compose 内已写为 `${VAR}` 占位）、运维面板（`ziwei-ops`，必须自行配置访问口令 `config.json` 并限制监听地址，切勿未鉴权暴露公网）。

---

## 七、架构总览

墨荆采用**「本地排盘为主、服务端能力为辅」**的架构：

```
┌────────────────────────────────────────────────────────────────────┐
│                       客户端（Flutter / 四平台）                    │
│  lib/engine/ 纯 Dart 离线排盘（紫微、八字、吠陀、二十余门术数）      │
│  lib/pages + lib/widgets + lib/design 墨金/水墨主题 UI               │
│  lib/remote 统一网络层（x-auth-token / JWT 刷新 / 超时 / 幂等请求ID）│
└───────────────────────────────┬────────────────────────────────────┘
                                │ HTTPS（用户自行配置的 MJ_API）
                                ▼
┌────────────────────────────────────────────────────────────────────┐
│                         服务端（server/）                           │
│  nginx（TLS / 限流 / 下载文件精确放行 / 410 退役包拦截 / 缓存头）    │
│    ├── Next.js ziwei-doushu (:3000)                                 │
│    │     ├── /api/interpret, /api/shushu/*, /api/bazi* ...（AI SSE）│
│    │     ├── /api/music/*, /api/knowledge/*, /api/v4/lookup         │
│    │     ├── /api/purchase/* ──────────────► MPAY 收银台 (:18082)   │
│    │     ├── /api/app/flutter-latest（读 public/app-version.json）  │
│    │     └── /api/auth/v1/* ──► NestJS shushu-auth (:3100, /api/v1) │
│    └── 静态资源 /res/v2/manifest.json、/res/v2/packages/*.zip       │
│  shushu-auth (:3100) ──► PostgreSQL（用户、会话、积分流水、邀请关系）│
│  MPAY (:18082) / acg-faka (:18081) ──► MySQL + Redis               │
│  ziwei-ops ──► 只读健康检查与本地策略核对（不发测试邮件/模型测活）   │
└────────────────────────────────────────────────────────────────────┘
```

详细分层规则、允许/禁止的依赖方向与模块职责见 [`docs/架构说明.md`](docs/架构说明.md)。

## 九、应用更新与资源热更新

墨荆区分两种更新，职责清晰、互不混淆：

### 1. 安装包版本更新（跳系统默认浏览器下载）

- 客户端在**启动时**和**「我的 → 软件与更新」手动检查时**，都会拉取 `GET /api/app/flutter-latest`（数据源为 `public/app-version.json`）中的 `versionCode`。
- 当线上 `versionCode` 大于本机版本时，弹出包含**版本号与更新内容**的弹窗（同一版本自动提醒一次，不反复骚扰）。
- 点击「前往下载」时，`apkUrl` 指向 `downloadPage`（`https://shushu.cyou/download.html` 或你自建站点的下载页），由系统**默认浏览器打开下载页**，用户自行选择对应平台安装包下载。
- **不在应用内强制下载安装包、不在应用内强制安装**；覆盖安装保留原有本地数据（前提是签名一致）。

### 2. 静态资源热更新（不碰代码）

- 用于更新静态资源（图片、JSON、文案、样式令牌等），通过 `/res/v2/manifest.json` 和 `/res/v2/packages/` 分发。
- 支持全量包与差分包、大小与 SHA-256 校验、安全解压（防路径穿越与解压炸弹）、原子切换、灰度比例与失败自动回滚。
- **严格只热更静态资源**，从不下发或执行任何 Dart / 原生可执行代码。

完整细节见 [`docs/热更新.md`](docs/热更新.md) 与 [`hotupdate/README.md`](hotupdate/README.md)。

</details>

<details>
<summary>完整目录</summary>

```
mojing/                              # 公开仓根目录（客户端源码置于根目录，服务端在 server/）
├── README.md                        # 本文件：项目总览、下载、全仓导览与快速上手
├── CHANGELOG.md                     # 客户端版本更新记录
├── LICENSE                          # PolyForm Noncommercial 1.0.0
├── pubspec.yaml / pubspec.lock      # Flutter 依赖与版本声明（2.2.10+2000030）
├── analysis_options.yaml            # Dart 静态分析规则
├── lib/                             # Flutter 客户端 Dart 源码（纯本地排盘 + 远程能力封装）
│   ├── main.dart / startup/         # 应用入口与墨金/水墨双开屏流程
│   ├── core/                        # 核心契约：api_config.dart（MJ_API 默认 ''）、热更文本读取
│   ├── domain/                      # 纯 Dart 领域模型（命盘历史、回收站条目等）
│   ├── engine/                      # 纯 Dart 离线排盘引擎（紫微/八字/吠陀/二十余门术数/星历）
│   ├── data/                        # 静态资料、城市经纬度、古籍索引、本地解读模板、合规文案
│   ├── remote/                      # 网络接口层（统一 MjHttp 客户端、认证、AI SSE、音乐、历史、内购）
│   ├── state/                       # 全局状态、登录态、积分、主题、画质自适应、本地持久化
│   ├── design/                      # 墨金 / 水墨设计令牌（颜色、字号、圆角、间距、动效）
│   ├── widgets/                     # 通用组件（纸感卡片、盘面、K 线、模型选择器等）
│   ├── pages/                       # 一级页面与 pages/methods/ 下 40+ 门术数工作台
│   ├── music/                       # 音乐播放队列与控制器
│   ├── update/                      # 版本检查与跳浏览器下载、热更资源加载
│   └── app_version.dart             # 版本号常量（与 pubspec.yaml 同步维护）
├── android/ ios/ macos/ windows/    # 四平台原生宿主工程（不含签名密钥与 local.properties）
├── assets/                          # 字体（SIL OFL）、品牌图标、内置古籍与合规文本
├── packages/                        # 本地依赖包：mojing_hot_update_core / mojing_hot_update
├── hotupdate/                       # Rust 热更新内核（FFI/CLI）、脚本、Nginx 片段与 01~09 设计文档
├── test/                            # 单元测试、Widget 测试、黄金样本对拍、架构分层守卫测试
├── tools/                           # 客户端辅助工具脚本
├── server/                          # 【服务端完整源码（脱敏）】详见 server/README.md
│   ├── README.md                    # 服务端总架构图、模块说明、环境变量表与部署顺序
│   ├── ziwei-doushu/                # Next.js 官网与 API 主站（30 个 app/api 路由、排盘/AI 逻辑）
│   ├── shushu-auth/                 # NestJS 认证与积分服务（完整 dist/、src/、邮件模板）
│   ├── ziwei-ops/                   # 运维面板 Node.js 服务（v2.6.4 全代码，不含 config.json 密码文件）
│   ├── faka-stack/                  # acg-faka 发卡 + MPAY 收银台 PHP 源码与 docker-compose 模板
│   ├── nginx-conf/                  # 主站、支付回调、直连与证书站点 nginx 配置
│   ├── systemd-units/               # 所有 .service / .timer 与 drop-in 单元文件
│   ├── ops-scripts/                 # 备份同步、清理、GitHub 快照等服务器运维脚本
│   ├── cdn-node/                    # CDN 边缘缓存节点 nginx 配置模板
│   └── data-node/                   # 数据节点状态采集、清理脚本与 systemd 单元
└── docs/                            # 项目文档（客户端 + 服务端 + API + 安全）
    ├── 架构说明.md                  # 客户端分层与全栈拓扑、数据流与设计边界
    ├── 开发与构建.md                # 环境依赖、四平台构建命令、签名、测试与 CI 构建
    ├── 功能特性.md                  # 全功能清单、积分价目、平台矩阵与版本演进
    ├── 热更新.md                    # 静态资源热更新协议、安全约束与 Rust/Dart 链路
    ├── 服务端部署指南.md            # 从零自建全栈服务端的分步部署手册
    ├── API接口说明.md               # 认证、人机验证、邮箱验证、积分、AI、排盘、音乐、内购 API 契约
    ├── 安全与脱敏说明.md            # 脱敏范围、占位符图例、零密钥原则与模型零测活说明
    ├── ARCHITECTURE.md              # 英文架构补充说明
    ├── ENGINE_PORT.md               # 英文排盘引擎移植说明
    └── FEATURE_MATRIX.md            # 英文功能矩阵
```

> 说明：客户端 Flutter 源码放在仓库根目录，方便执行 `flutter pub get` 直接开发与构建；服务端代码统一放在 `server/` 目录。客户端 `lib/` 与私有仓 `app-flutter/lib/` 完全一致，`lib/core/api_config.dart` 中 `MJ_API` 默认保持空字符串。

</details>

## 使用许可

- **代码主许可**：PolyForm Noncommercial 1.0.0（见根目录 [`LICENSE`](LICENSE)），**允许个人学习、研究与非商业使用，禁止商业用途**。版权所有 © 2026 fdbibi9-hue。
- **字体许可**：`assets/` 内字体遵循 SIL Open Font License（见 `assets/legal/`）。
- **古籍与知识库资料**：遵循各自原始版权与开放许可；标注 CC BY-NC-SA 4.0 的内容禁止商用且需署名-相同方式共享。
- **第三方开源组件**：紫微算法参考自 iztro（MIT）、农历换算 lunar 库（MIT）以及 `pubspec.yaml` / `server/*/package.json` 所列开源依赖，均遵循其原始许可证。
- **服务端 PHP 组件**：`server/faka-stack/` 内 acg-faka 与 MPAY 相关源码遵循其各自上游许可证；请在使用前阅读对应子目录内的许可证说明并遵守其分发与使用条款。
