# 墨荆（Mojing）

> 东方术数研习 · Flutter 原生多端客户端（Android / iOS / Windows / macOS）
>
> **开源协议：PolyForm Noncommercial 1.0.0 —— 仅限非商业用途，禁止商用。**

<img src="assets/brand/app_icon.png" width="132" alt="墨荆应用图标">

墨荆是一款以中华传统术数为主题的应用：紫微斗数、子平八字、吠陀占星与二十多门术数排盘**全部在本机完成**，离线也能排盘；联网时可使用 AI 解读、国风音乐、古籍知识库与人生 K 线等能力。

- 官网 / 下载页：<https://shushu.cyou/download.html>
- 官方邮箱：support@shushu.cyou
- 官方 QQ：2629932694　·　QQ 群：586147774
- 当前版本：`2.2.9`
- 更新日志：[`CHANGELOG.md`](CHANGELOG.md)

## 2.2.9 全平台安装包（8 个）

所有安装包同步发布在 GitHub Releases（[`v2.2.9`](https://github.com/fdbibi9-hue/mojing/releases/tag/v2.2.9)）；官网下载页 `https://shushu.cyou/download.html` 提供国内加速下载。

| 平台 | 适用人群 | 安装包 | 特效 |
|---|---|---|---|
| Android 64 位 | 兼容 Android 7.0 及以上，主推 | `mojing-2.2.9-arm64.apk`（约 29.3 MB） | 全特效 |
| Android 32 位 | 兼容 Android 7.0 及以上，旧机备用 | `mojing-2.2.9-arm32.apk`（约 27.1 MB） | 无特效 |
| iOS 26+ | 支持 iPhone 15 及以上，主推 | `mojing-2.2.9-ios26-full.ipa`（约 17.7 MB） | 全特效 |
| iOS 16+ 兼容包 | 推荐 iPhone 11 及以上用户使用 | `mojing-2.2.9-ios16-compat.ipa`（约 17.7 MB） | 无特效 |
| Windows 10+ | 兼容 Win10 及以上 | `mojing-2.2.9-windows10-noeffect.zip`（约 20.8 MB） | 无特效 |
| Windows 11+ | 推荐 Win11 用户 | `mojing-2.2.9-windows11-full.zip`（约 20.8 MB） | 全特效 |
| macOS 26+ | 推荐 macOS 26 用户 | `mojing-2.2.9-macos26-full.zip`（约 30.3 MB） | 全特效 |
| macOS 16+ | 推荐 macOS 16 用户 | `mojing-2.2.9-macos16-noeffect.zip`（约 30.3 MB） | 无特效 |

> **苹果端（iOS / macOS）安装与签名说明**：苹果端安装包暂未签名 / 暂未测试，可能需要按官网下载页的「安装与签名」步骤自行处理，**可能会有 Bug，遇到问题请反馈**。Android / Windows 正常下载第 1 个即可，无法使用再下载第 2 个；iOS / macOS 同样优先主推包。

> 本仓库是墨荆**唯一的公开仓库**，包含多端 Flutter 客户端完整源码与相应文档（已脱敏），不包含服务端代码、任何 API Key、签名证书或用户数据。联网能力需要自行部署兼容的后端，或通过 `--dart-define=MJ_API=...` 指向你自己的服务。

---

## 功能特性

### 排盘引擎（全部本地、离线可用）

- **紫微斗数**：十二宫、十四主星、辅星、四化、大限、流年流月、格局判定、空宫借星、宫干自化
- **子平八字**：四柱、十神、大运、流年，支持八字反推
- **吠陀占星**：恒星黄道、二十七宿、大运（自包含星历实现）
- **合盘**：紫微双盘对照与合盘解读
- **二十余门术数**：六爻、奇门遁甲、大六壬、梅花易数、太乙神数、小六壬、皇极经世、玄空飞星、八宅、七政四余、五运六气、黄历、灵签、塔罗、雷诺曼、MBTI、解梦、相术、测字、卡巴拉、卜卦占星、择时占星等
- **人生 K 线**：综合多门术数绘制人生走势曲线

### AI 解读

- 三档解读：**本地**（规则模板，不耗积分）、**快速**、**完整**
- 三种场景：紫微、八字、合盘，以及各门二级术数的解读
- 模型按账号分组展示（ChatGPT / Gemini / Claude / DeepSeek / GLM / 其他国产模型），仅展示并调用所在分组可用的模型
- 流式输出、三档结果独立缓存、失败自动退回积分
- 手相 / 面相：选图压缩后上传，由视觉模型解读

### 内容与体验

- **音乐**：在线搜索、试听、按积分下载
- **知识库**：古籍原典、紫微十四主星专题、术数资料集、v4.0 数据参考（674,976 张命盘）
- **双主题**：墨金深色与白色淡灰「水墨」一键切换；两套独立开屏动画随主题切换
- **画质自适应**：按机型和屏幕自动调节模糊、动画与光效，手动画质优先；部分平台提供无特效精简包
- **资源热更新**：图片、JSON、文本、样式令牌等静态资源可增量更新（不下发、不执行任何代码）
- **账户与积分**：邮箱验证码注册 / 登录、每日签到、邀请奖励、积分流水、充值内购
- **排盘记录**：删除前弹窗确认，回收站支持恢复与彻底删除

### 隐私与安全

- 出生信息与命盘计算默认只保存在本机，不自动上传
- 安装包内**零密钥**：所有上游 AI Key、支付密钥、邮箱凭据均由服务端持有
- Android 禁止明文 HTTP（`usesCleartextTraffic=false`），关闭应用备份与换机迁移导出

---

## 技术栈

| 层面 | 技术 |
|---|---|
| 客户端 | Flutter / Dart 3（Material 定制，无第三方 UI 框架） |
| 平台 | Android（Kotlin 宿主）/ iOS / Windows / macOS |
| 状态与存储 | ChangeNotifier + `shared_preferences` + 本地文件缓存 |
| 网络 | `dart:io HttpClient`（统一请求层）、SSE 流式解析 |
| 排盘引擎 | 纯 Dart 实现（农历 `lunar`、自包含星历） |
| 热更新 | Rust FFI（SHA-256 / 安全解压 / bsdiff / 原子切换）+ Dart 调度层 + Flutter UI |
| 音频 | `just_audio` + `audio_session` |
| 图片 | `image_picker` + `image` |
| 测试 | `flutter_test`，含排盘黄金样本、分层依赖边界守卫、布局与视觉冒烟测试 |

---

## 分层架构与仓库结构

```
.
├── lib/
│   ├── core/            核心契约：后端配置与异常、热更资源读取接口（不依赖任何业务层）
│   ├── domain/          纯 Dart 领域模型（起课历史 / 回收站条目等）
│   ├── design/          设计令牌与主题（单一来源）
│   ├── widgets/         通用基础组件（纸感卡片、液态玻璃、五栏导航等）
│   ├── pages/           页面（首页、命盘、解读、知识库、音乐、我的…）
│   │   └── methods/     各门术数页面
│   ├── engine/          本地排盘引擎
│   │   ├── iztro/       紫微斗数
│   │   ├── bazi/        子平八字
│   │   ├── vedic/       吠陀占星
│   │   ├── shushu/      二十余门术数
│   │   └── astro/       星历与天文计算
│   ├── remote/          服务端接口层（AI / 账户 / 音乐 / 知识库 / 历史）
│   ├── music/           音乐播放控制器与队列
│   ├── state/           全局状态、画质档位、缓存
│   ├── startup/         开屏动画与启动流程
│   ├── update/          版本检查、下载跳转、热更资源重载
│   └── data/            城市、古籍索引、模板、题库、门派配置等静态数据
├── android/             Android 工程（Kotlin / Gradle）
├── ios/                 iOS 工程
├── windows/             Windows 工程
├── macos/               macOS 工程
├── assets/              字体、图标、内置古籍 JSON、字体许可
├── packages/            热更新 Dart 包（mojing_hot_update / _core）
├── hotupdate/           热更新方案：Rust 源码、CLI、脚本、服务端片段与设计文档
├── test/                单元测试、Widget 测试、黄金样本、分层边界测试
├── tools/               辅助脚本（古籍数据生成、字体处理）
├── docs/                项目文档
├── pubspec.yaml
└── LICENSE
```

依赖方向：`core → domain → engine/data → remote → state/music/update → widgets → pages → startup/main`。下层不得反向引用上层；`test/architecture_layers_test.dart` 会在 `flutter test` 时自动检查。详见 [`docs/架构说明.md`](docs/架构说明.md)。

---

## 快速开始

环境要求：Flutter ≥ 3.50（Dart ≥ 3.14）、对应平台工具链（Android SDK / Xcode / Visual Studio / Xcode macOS）。

```bash
flutter pub get
flutter analyze
flutter test
```

### Android 构建

```bash
# 64 位全特效版（主推）
flutter build apk --release --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols --dart-define=MJ_NO_EFFECTS=false

# 32 位无特效版（兼容旧机）
flutter build apk --release --target-platform android-arm --obfuscate --split-debug-info=build/symbols --dart-define=MJ_NO_EFFECTS=true
```

### iOS / macOS 构建

```bash
# iOS（在 macOS 上，需先按 Xcode 要求配置签名）
flutter build ipa --release --dart-define=MJ_NO_EFFECTS=false   # iOS 26+ 全特效
flutter build ipa --release --dart-define=MJ_NO_EFFECTS=true    # iOS 16+ 兼容包

# macOS
flutter build macos --release --dart-define=MJ_NO_EFFECTS=false # macOS 26+ 全特效
flutter build macos --release --dart-define=MJ_NO_EFFECTS=true  # macOS 16+ 无特效
```

### Windows 构建

```bash
flutter build windows --release --dart-define=MJ_NO_EFFECTS=true   # Windows 10+ 无特效
flutter build windows --release --dart-define=MJ_NO_EFFECTS=false  # Windows 11+ 全特效
```

具体打包与校验脚本见 [`docs/开发与构建.md`](docs/开发与构建.md)。

### 配置你自己的后端

本仓库**不内置任何后端地址或密钥**，下载源码后请自行部署兼容的后端，并在构建时通过 `MJ_API` 指定（未配置时本地排盘、八字、吠陀、术数等离线功能可正常使用，联网功能会提示「后端地址未配置」）：

```bash
flutter build apk --release --target-platform android-arm64 --dart-define=MJ_API=https://your-server.example
```

后端需要实现的接口清单见 [`docs/架构说明.md`](docs/架构说明.md) 第五节。

### 发布签名

仓库不包含任何签名文件或证书。Android 正式包：将 `android/key.properties.example` 复制为 `android/key.properties`，填入**你自己的** keystore 路径与口令；`key.properties` 与 `*.jks` 已被 `.gitignore` 忽略。iOS / macOS 需使用你自己的 Apple Developer 证书与描述文件签名；官方安装包暂未签名 / 暂未测试，按官网「安装与签名」说明操作，**可能会有 Bug，遇到问题请反馈**。

### 热更新

热更新只针对静态资源，设计与接入说明见 [`hotupdate/README.md`](hotupdate/README.md) 与 [`hotupdate/docs/`](hotupdate/docs)。Rust 工具链与 Android NDK 用于编译 FFI 动态库；不修改热更新功能时无需重新编译。

---

## 文档

- [`docs/架构说明.md`](docs/架构说明.md) —— 分层架构与依赖规则、本地 / 远程分工、设计约束
- [`docs/功能特性.md`](docs/功能特性.md) —— 功能清单与页面地图
- [`docs/开发与构建.md`](docs/开发与构建.md) —— 环境、多平台构建、测试与发布流程
- [`docs/热更新.md`](docs/热更新.md) —— 资源热更新概览

---

## 开源协议

本项目采用 **[PolyForm Noncommercial License 1.0.0](LICENSE)**：

- ✅ 允许：个人学习、研究、实验、自用、业余项目，以及教育 / 公益 / 研究机构等非商业用途使用与修改
- ❌ 禁止：任何商业用途（包括但不限于商业产品销售、付费服务、商业广告变现、企业内部商业部署等）
- 分发或修改时须保留本协议与版权声明

内置字体遵循各自 SIL Open Font License（见 `assets/legal/`）；古籍与知识库资料的许可见应用内说明，标注 CC BY-NC-SA 4.0 的内容不得商用。

## 免责声明

墨荆提供的术数排盘与生成内容属于中华传统文化研究范畴，仅供参考与自我省思，**不构成医疗、法律、投资、婚姻等任何专业意见或决策依据**。AI 生成文字可能存在不准确之处，请理性看待、自行判断。

---

Copyright © 2026 fdbibi9-hue
