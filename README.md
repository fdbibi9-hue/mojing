# 墨荆（Mojing）

> 东方术数研习 · Flutter 原生多端客户端 + 完整服务端源码（公开脱敏版）
>
> **开源协议：PolyForm Noncommercial 1.0.0 —— 仅限非商业用途，禁止商用。**

<img src="assets/brand/app_icon.png" width="132" alt="墨荆应用图标">

墨荆是一款以中华传统术数为主题的应用：紫微斗数、子平八字、吠陀占星与二十余门术数排盘**全部在本机完成**，离线也能排盘；联网时可使用 AI 解读、国风音乐、古籍知识库、积分与内购、人生 K 线等能力。

本仓库是墨荆对外公开的完整代码仓，包含：

1. **Flutter 全平台客户端完整源码**（`lib/`、`android/`、`ios/`、`macos/`、`windows/`、`packages/`、`assets/`、`test/`、`hotupdate/`、`tools/`），与生产客户端源码一致；
2. **服务端完整源码与配置模板**（`server/`）：Next.js 官网与排盘/AI API 主站、NestJS 账户认证与积分奖励服务（含完整编译产物 `dist/`）、Node.js 运维面板、发卡/收银台 PHP 代码与 Docker Compose 编排、nginx 反代配置、systemd 服务与定时器单元、CDN 节点配置、数据节点脚本、运维脚本；
3. **全栈文档**（`docs/`）：架构说明、开发与构建、功能特性、模型群组与套餐定价说明、资源热更新、服务端部署指南、API 接口说明、安全与脱敏说明。

> **安全与脱敏承诺**：本公开仓不含任何真实 API Key、数据库密码、JWT 密钥、邮箱口令、Cloudflare Token、SSH 私钥、安卓签名密钥、支付私钥、内网/源站真实 IP 或个人隐私邮箱；`MJ_API` 默认值为空字符串 `''`，不内置后端地址。所有服务端环境变量均需自行填写。

---

## 目录

- [一、联系方式与官网](#一联系方式与官网)
- [二、2.3.0 全平台安装包（4 个正式版）](#二230-全平台安装包4-个正式版)
- [三、当前核心特性与版本亮点](#三当前核心特性与版本亮点)
- [四、仓库目录全景](#四仓库目录全景)
- [五、客户端快速开始](#五客户端快速开始)
- [六、服务端快速开始](#六服务端快速开始)
- [七、架构总览](#七架构总览)
- [八、账户注册、邮箱验证与积分权益](#八账户注册邮箱验证与积分权益)
- [九、应用更新与资源热更新](#九应用更新与资源热更新)
- [十、服务稳定性与零测活原则](#十服务稳定性与零测活原则)
- [十一、文档索引](#十一文档索引)
- [十二、开源协议与素材许可](#十二开源协议与素材许可)

---

## 一、联系方式与官网

- 官网 / 下载页：<https://shushu.cyou/download.html>
- 官方邮箱：`support@shushu.cyou`
- 官方 QQ：`2629932694`　·　QQ 群：`586147774`
- 当前客户端版本：安卓 `2.6.4`（versionCode `2000048`）；iOS 26、Windows 11、macOS 26 目前停留在 `2.3.0`
- 本仓库客户端源码为安卓 2.6.4 对应源码；更新内容见 [`CHANGELOG.md`](CHANGELOG.md)
- 运维面板当前版本：`v2.6.4`（`2000064`）
- 更新日志：[`CHANGELOG.md`](CHANGELOG.md)

---

## 当前安卓版本 2.6.4

安卓 64 位最新版是 **2.6.4**，可在官网下载页下载：[https://shushu.cyou/download.html](https://shushu.cyou/download.html)（安装包 `mojing-2.6.4-arm64.apk`，25,831,688 字节，约 24.63 MB，SHA-256 `a79a410b88897dae427b399ea3081cb699e7badd2609906056f90b8dfa45e760`）。

价格说明：现在按 **1 元 = 100 积分** 计算。排盘和手机本地解读免费；快速解读 300 积分，完整解读 900 积分（验证邮箱后分别是 270 和 810 积分）。价格以应用内显示为准。

下表是 2.3.0 时期发布在 GitHub Releases 的 4 个安装包，保留作为历史记录。

## 二、2.3.0 全平台安装包（4 个正式版）

所有安装包同步发布在 GitHub Releases（[`v2.3.0`](https://github.com/fdbibi9-hue/mojing/releases/tag/v2.3.0)）；官网下载页 [`https://shushu.cyou/download.html`](https://shushu.cyou/download.html) 提供国内 CDN 加速下载。客户端与 Web 模型选择器已同步 2.3.0 模型与默认 DeepSeek 策略。

| 平台 | 适用系统 | 安装包文件名 | 大小（字节 / 约值） | SHA-256 | 下载链接 |
|---|---|---|---|---|---|
| Android 64 位（正式签名） | Android 7.0+，arm64-v8a | `mojing-2.3.0-arm64.apk` | 30,673,940（29.3 MB） | `a4642d15e89bce27879d7d798a058b76e36ef06b1dc5887352d5f4614151cfc4` | [GitHub 下载](https://github.com/fdbibi9-hue/mojing/releases/download/v2.3.0/mojing-2.3.0-arm64.apk) · [CDN 下载](https://cdn.shushu.cyou/files/mojing-2.3.0-arm64.apk?v=2.3.0) |
| iOS 26+（未签名 .ipa，需自签） | iOS 26.0+ | `mojing-2.3.0-ios26-full.ipa` | 18,529,271（17.7 MB） | `5bfc9b4807910e04733b46aebf951e2205b2078b076705c94d12de9cf93085ef` | [GitHub 下载](https://github.com/fdbibi9-hue/mojing/releases/download/v2.3.0/mojing-2.3.0-ios26-full.ipa) · [CDN 下载](https://cdn.shushu.cyou/files/mojing-2.3.0-ios26-full.ipa?v=2.3.0) |
| Windows 11+（免安装 zip） | Windows 11+，x64 | `mojing-2.3.0-windows11-full.zip` | 21,808,696（20.8 MB） | `316a19fd669cd77405b138aa930214d849e66339fe81595e2ea7dd97dd195696` | [GitHub 下载](https://github.com/fdbibi9-hue/mojing/releases/download/v2.3.0/mojing-2.3.0-windows11-full.zip) · [CDN 下载](https://cdn.shushu.cyou/files/mojing-2.3.0-windows11-full.zip?v=2.3.0) |
| macOS 26+（通用二进制） | macOS 26.0+，Apple 芯片 / Intel | `mojing-2.3.0-macos26-full.zip` | 31,781,220（30.3 MB） | `a492cfdb5b9e2a187615c32afb6a6884ef89a3ae93791aac0b2f6002007925cd` | [GitHub 下载](https://github.com/fdbibi9-hue/mojing/releases/download/v2.3.0/mojing-2.3.0-macos26-full.zip) · [CDN 下载](https://cdn.shushu.cyou/files/mojing-2.3.0-macos26-full.zip?v=2.3.0) |

> **平台精简说明**：自 2.2.10 起官方安装包统一精简为以上 **4 个全特效正式包**（安卓只留 64 位 `arm64-v8a`、Windows 只留 Win11、苹果只留 iOS 26 与 macOS 26），2.3.0 继续保持。原安卓 32 位（`arm`）、iOS 16 兼容包、Windows 10 包、macOS 16 包以及旧版本安装包均已从官网下载页、CDN 和版本清单中退役（请求旧文件名返回 HTTP 410）。Flutter 代码本身保留 `MJ_NO_EFFECTS` 编译开关，可自行构建其它变体。

> **苹果端（iOS / macOS）安装与签名说明**：苹果端安装包**暂未签名 / 暂未公证实测**，可能需要按官网下载页「安装与签名」说明自行处理（如 Sideloadly / AltStore 自签、macOS 右键「打开」或移除隔离属性），**可能会有 Bug，遇到问题请反馈至 `support@shushu.cyou`**。

> **安卓签名证书指纹**：正式签名证书 SHA-256 为 `468b0770ec15f2b8bb6993b5625cfbc69d28cef8effcb681f0d102aab98df195`。自行构建或二次打包时签名证书不同，覆盖安装官方包前需先备份并卸载旧签名包（系统签名机制限制）。

---

## 三、当前核心特性与版本亮点

### 2.3.0 新体验：新模型标准化上架 · 全员默认免费 DeepSeek · 五大新模型群组

1. **4 款新模型上架，客户端显示名标准化**：接入蚂蚁数科 MaaS（`antdigital`）上游，新增 **`Kimi K3.1 Pro`**（`kimi-k3.1-pro`）、**`Qwen 4 Max`**（`qwen4-max`）、**`MiniMax M4`**（`minimax-m4`）、**`GLM 5.4`**（`glm-5.4`），客户端、Web 与服务端 `LABELS` 显示名称完全一致。
2. **模型来源与旧模型清理**：下线 `xing4.1-preview` 并删除整个 `teleai` 来源；当前共 **11 个上游来源**。Arcabox 来源的 GPT 6.1 Sol / 6.2 Sol / 6.3 Astra 已与供应商 `/models` 列表核对完全一致（3 个模型零增删）。OpenCode 3 个免费模型经本机喜鹊（Magpie）网关链路测活正常可用（流式与非流式均正常）。
3. **全员与新用户默认免费 DeepSeek**：当前**所有已有用户与新注册用户默认只开通 `DeepSeek` 模型群组**（含 DeepSeek 文字模型与手相/面相视觉模型），注册完成后即可直接使用 DeepSeek；管理员后续可在运维面板「模型分组与用户群组」逐个或批量调整。
4. **新增 5 个模型群组**：在原有 ChatGPT、Gemini、Claude、DeepSeek、GLM、其他国模基础上，新增 **千问（`qwen`）、混元（`hunyuan`）、Kimi（`kimi`）、Mimo（`mimo`）、MiniMax（`minimax`）** 五个独立群组，共 **11 个模型群组**。
5. **发卡套餐价格同步更新**：商城更新为新模型阵容套餐（含全模型 ¥88、五大模型家族 ¥68、国模四组 ¥25 等组合及 5 个新群组单品；DeepSeek 因默认免费不再单卖），购买新群组与现有群组自动求并集，不会冲掉默认 DeepSeek。
6. **运维面板 v2.6.4 同步更新**：面板模型分组扩展至 11 组、模型池与新文字模型清单同步、默认 DeepSeek 提示文案更新，发布自检、CDN 缓存核对、认证策略核对（兼容 `V1.0.19`）与告警中心恢复正常。

### 2.2.10 注册机制（延续至 2.3.0）：注册免邮箱验证码 + 人机验证防刷

1. **注册只需四要素**：邮箱 + 密码 + 邀请码 + 算术人机验证（`captchaToken` + `captchaAnswer`）。
   - 人机验证由服务端签发 HMAC 签名挑战题（加减法，5 分钟有效、一次性使用、服务端防重放）。
   - 注册阶段**不向邮箱发送验证码**，注册成功直接登录。
2. **邮箱验证码验证移到「我的」**：
   - 登录后在「我的 → 邮箱验证」发送 6 位验证码并填写，即可完成邮箱归属验证。
   - 严格校验**只能验证本人当前账号的邮箱**（服务端校验归属，防止绑定他人邮箱）。
   - 老客户端兼容：仍传邮箱 `code` 的旧版客户端可继续走原邮箱验证码注册通道，平滑过渡。
3. **验证后的真实权益**：
   - 完成邮箱验证后，AI 解读积分消耗享 **9 折**（`discount = 0.9`）。
   - 新用户注册自动获得自己的专属邀请码；邀请奖励在**被邀请人完成邮箱验证后**结算给邀请人（按 `referralRewardedAt` 幂等 + 数据库行锁防重复发放，杜绝批量虚假邮箱刷奖励）。
4. **全站 AI 频率保护**：共享 **1 分钟最多 60 次请求**，超出进入 **5 分钟冷却保护**，冷却期间不消耗积分。

---

## 四、仓库目录全景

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

---

## 五、客户端快速开始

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

### 3. 构建四平台正式版（全特效，对应官方 2.3.0 配置）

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

---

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

---

## 八、账户注册、邮箱验证与积分权益

### 1. 注册与验证流程接口

| 环节 | 接口（统一走同源 `/api/auth/v1` 前缀） | 行为 |
|---|---|---|
| 获取人机验证题 | `GET /api/auth/v1/auth/captcha` | 返回 `{ token, question, expiresIn }`，5 分钟有效，单题单次有效 |
| 新流程注册（推荐） | `POST /api/auth/v1/auth/email/register` | 提交 `{ email, password, inviteCode, captchaToken, captchaAnswer }`，不发邮件，直接返回 JWT 登录 |
| 兼容旧流程注册 | 同上 | 若未传 `captchaToken/captchaAnswer` 而传了 `code`（邮箱验证码），走旧邮箱验证码校验兼容通道 |
| 「我的」发送邮箱验证码 | `POST /api/auth/v1/auth/email/resend` | 提交 `{ email }`（须为当前登录账号邮箱），发送 `purpose=verify` 用途验证码；**不要用** `send-code`（那是登录验证码） |
| 「我的」核销邮箱验证码 | `POST /api/auth/v1/auth/email/confirm-code` | 提交 `{ email, code }`（带登录态 `x-auth-token`），服务端校验本人邮箱归属后落库 `emailVerifiedAt` |
| 邮箱验证码登录 | `POST /api/auth/v1/auth/email/send-code` + `/code-login` | 发送登录验证码并登录（与「邮箱验证」验证码用途分离） |

### 2. 积分消耗与权益表（`rewards-settings.json` 默认值）

| 项目 | 数值 | 说明 |
|---|---|---|
| 新用户初始积分 | 1000（`defaultPoints`） | 注册成功后默认赠送 |
| 每日签到 | +1000（`checkin`） | 每日签到奖励 |
| 邮箱验证后 AI 折扣 | 0.9（9 折，`discount`） | 未验证邮箱按原价 1.0 计费 |
| 快速解读（quick） | 30 积分基础价 | 深入程度较轻的快速解读 |
| 完整解读（full） | 50 积分基础价 | 深入展开完整解读 |
| 盘面要点（chart） | 10 积分基础价 | 盘面速览 |
| 本地解读（local） | 0 积分 | 本地模板，不联网、不扣分 |
| 紫微附加倍率 | 1.5（`ziweiSurcharge`） | 紫微体系加权 |
| 合盘附加倍率 | 3（`hemingSurcharge`） | 合盘解读加权 |
| 邀请奖励 | 1000（`referralBonus`） | 被邀请人完成邮箱验证后结算给邀请人（幂等防刷） |
| 音乐下载 | 1000 积分/首，每日限 1 首 | `musicDownloadCost` / `musicDownloadDailyLimit` |

> 积分单价与折扣以服务端 `server/shushu-auth/rewards-settings.json` 为准，上表为该文件默认出厂值。所有扣费请求带幂等键（`x-request-id`），AI 限流冷却期间不扣分。

---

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

---

## 十、服务稳定性与零测活原则

墨荆在客户端、运维面板与自动化脚本中严格执行以下稳定性与隐私纪律：

1. **零 AI 模型测活**：后台运维检查、健康检查脚本与文档配套工具**绝不向 AI 上游发送测试对话、不做模型探测 ping、不增加任何额外模型探针**。线上可用性检查只读取本地配置、文件状态、服务存活状态与已有指标。
2. **文字与图像模型分工明确**：文字解读模型在文字模型组内随机调度（同名不同来源构成复合 ID 自动均衡与故障切换）；**图片/视觉模型只用于手相、面相等相术视觉解读场景**，不混用于纯文字排盘解读。
3. **防刷与频率保护**：注册人机验证防机器批量注册；AI 全站共享 **1 分钟 60 次请求**上限，超限进入 **5 分钟保护冷却**，期间不消耗用户积分；积分扣除基于请求 ID 幂等。
4. **运维面板鉴权保护与版本自检**：运维面板当前版本 **v2.6.4（`2000064`）**，支持 **11 个模型群组**查看与逐个/批量调整、`TEXT_ORDER` 与新模型池同步、注册/邮箱验证策略与 4 包矩阵只读核对；运维接口（如 `/api/auth-policy`、`/api/cdn`、`/api/release/check`、`/api/model-groups`）均需登录鉴权，未登录访问返回 **401**。

---

## 十一、文档索引

| 文档 | 内容 |
|---|---|
| [`docs/架构说明.md`](docs/架构说明.md) | 客户端分层架构、依赖守卫规则、服务端拓扑、核心数据流与安全边界 |
| [`docs/开发与构建.md`](docs/开发与构建.md) | 开发环境、四平台构建命令、安卓签名、低内存构建、测试与 CI 说明 |
| [`docs/功能特性.md`](docs/功能特性.md) | 本地排盘体系、页面地图、双主题与画质、积分权益、平台矩阵与历史版本记录 |
| [`docs/模型群组与套餐定价说明.md`](docs/模型群组与套餐定价说明.md) | **2.3.0 模型总表**：11 来源、22 文字模型标准名、视觉池、7 档分档、11 群组归属规则、默认 DeepSeek 策略与商城套餐价格全表 |
| [`docs/热更新.md`](docs/热更新.md) | 静态资源热更新协议、manifest 规范、安全回滚机制与 Rust/Dart 目录导览 |
| [`docs/服务端部署指南.md`](docs/服务端部署指南.md) | 服务端各组件环境变量清单、数据库初始化、进程守护、nginx、CDN、定时备份与故障排查 |
| [`docs/API接口说明.md`](docs/API接口说明.md) | 客户端可调用的全部接口契约（认证/人机验证/邮箱验证/积分/AI/排盘/音乐/内购/更新）与示例报文 |
| [`docs/安全与脱敏说明.md`](docs/安全与脱敏说明.md) | 公开仓脱敏机制、IP/密钥占位符图例、自行部署安全加固清单与零测活承诺 |
| [`server/README.md`](server/README.md) | 服务端源码目录详解、子系统交互图、配置项说明与部署顺序 |
| [`hotupdate/README.md`](hotupdate/README.md) | 静态资源热更新系统完整方案（另见 `hotupdate/docs/` 下 01~09 专题文档） |
| [`CHANGELOG.md`](CHANGELOG.md) | 客户端历史版本更新记录 |

---

## 十二、开源协议与素材许可

- **代码主许可**：PolyForm Noncommercial 1.0.0（见根目录 [`LICENSE`](LICENSE)），**允许个人学习、研究与非商业使用，禁止商业用途**。版权所有 © 2026 fdbibi9-hue。
- **字体许可**：`assets/` 内字体遵循 SIL Open Font License（见 `assets/legal/`）。
- **古籍与知识库资料**：遵循各自原始版权与开放许可；标注 CC BY-NC-SA 4.0 的内容禁止商用且需署名-相同方式共享。
- **第三方开源组件**：紫微算法参考自 iztro（MIT）、农历换算 lunar 库（MIT）以及 `pubspec.yaml` / `server/*/package.json` 所列开源依赖，均遵循其原始许可证。
- **服务端 PHP 组件**：`server/faka-stack/` 内 acg-faka 与 MPAY 相关源码遵循其各自上游许可证；请在使用前阅读对应子目录内的许可证说明并遵守其分发与使用条款。
