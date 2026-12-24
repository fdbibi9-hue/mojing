# 墨荆 Flutter 安卓客户端 · 架构分工

> 定稿时间：2026-12-13
> 原则：**能本地的全部本地，只有必须服务端的才走服务端。**

## 一、总览

```
┌─────────────────────────────────────────────┐
│           Flutter APK（com.mojing.app）      │
│                                             │
│  本地实现（不联网也能用）                     │
│  · 排盘引擎：紫微 / 八字 / 吠陀 / 25 门术数    │
│  · 全部 UI、排版、动效、导航                   │
│  · 账户界面、积分界面、设置                    │
│  · 内购入口（WebView 内嵌发卡页）              │
│  · 本地缓存（资料、播放列表、历史命盘）         │
│                                             │
│  远程调用（必须联网）                         │
│  · 音乐流媒体  → /api/music/*                │
│  · AI 模型与解读 → /api/models、/api/interpret│
│  · 知识库资料  → /api/knowledge/dataset      │
│  · v4.0 数据集 → /api/v4/lookup              │
│  · 账户与积分  → /api/auth/*、/api/points     │
│  · 内购发卡页  → faka.shushu.cyou            │
└─────────────────────────────────────────────┘
```

## 二、逐项分工

| 功能 | 归属 | 实现方式 |
|---|---|---|
| 紫微斗数排盘 | **本地** | Dart 引擎（移植 iztro 2.6.1） |
| 子平八字 | **本地** | Dart 引擎（移植 lib/bazi） |
| 吠陀占星 | **本地** | Dart + `astro_ephemeris` |
| 其余 25 门术数 | **本地** | Dart 引擎（移植 lib/shushu） |
| 全部页面与排版 | **本地** | Flutter，单一设计令牌 |
| 底部五栏导航 | **本地** | PageView + 跟手滑块 |
| 开屏动画 | **本地** | Flutter 动画 |
| 历史命盘 | **本地** | 本地存储 |
| 账户界面 | **本地 UI** + 远程 | 界面本地，数据走 `/api/auth/*` |
| 积分界面 | **本地 UI** + 远程 | 界面本地，数据走 `/api/points` |
| **内购** | **Flutter 内嵌** | WebView 加载 `faka.shushu.cyou`，见第四节 |
| **音乐** | **服务器** | `/api/music/url` 换址 → `/api/music/stream` 播放 |
| **AI 模型列表** | **服务器** | `/api/models`（18 条：1 智能 + 17 固定文字） |
| **AI 解读** | **服务器** | `/api/interpret` 等，需 `x-api-key` + `x-auth-token` |
| **知识库资料** | **服务器** | `/api/knowledge/dataset?name=`，五套白名单 |
| **v4.0 数据集** | **服务器** | `/api/v4/lookup`，155MB 不进包 |
| 热更新 | **分层** | Dart 代码走热更通道；资料本来就在服务器 |

## 三、包体收益

| 项 | 旧（APK 1.0.4） | 新（Flutter） |
|---|---|---|
| 音乐 | 打包 14M | **0**（服务器流式） |
| 知识库资料 | 打包 4.1M | **0**（服务器） |
| 倪海厦 / 古籍 | 打包 164K | **0**（服务器） |
| v4 数据集 | 0（已在服务器） | 0 |
| 字体 | 3.9M | 3.9M（必须留，否则掉字） |
| 排盘引擎 | JS 打包 | Dart 编译进包 |
| **合计** | **约 30MB** | **约 12MB** |

## 四、内购的关键约束（必须遵守）

现有实现是 `PurchaseActivity`（318 行）用**独立 WebView** 加载发卡页，
Flutter 侧改为内嵌 WebView，但有三条硬约束：

1. **UA 白名单**：`faka.shushu.cyou` 对普通浏览器 302 到下载页，
   只放行客户端 UA 白名单（`ShushuYanxi` | `MojingApp` | `MojingOps`）。
   → Flutter WebView 必须设置 `userAgent` 含 `MojingApp`，否则支付页打不开。
2. **直连 IP**：发卡站不走 Cloudflare，客户端直连 IP。域名解析异常时要有兜底。
3. **不在应用内强制下载**：支付完成后的安装包下载一律跳系统浏览器。

> 支付链路的退款入口目前全部关闭（mpay / 易支付 / ACG 均 403），
> **不要擅自重开**。

## 五、远程接口的坑

1. **音乐同源门禁**：`/api/music/*` 要求 Origin 或 Referer 至少一个且主机属本站。
   Flutter 的 `HttpClient` 默认都不带，必须在请求头补 `Referer: https://shushu.cyou/` 与 `Origin`。
   已由 `lib/remote/api_client.dart` 的 `MjHttp` 统一处理。
2. **AI 解读双头**：除 `x-api-key` 外还需 `x-auth-token` 登录态，
   未登录直接 401。页面要有"先登录"的明确指引，不能只显示"失败"。
3. **知识库白名单**：只接受 `bazi` / `meihua` / `huangji` / `tarot` / `face`，
   传其他值返回 400。
4. **`/api/runtime-health` 不带 `x-probe-key` 返回 403 是正常的**，不是故障。

## 六、目录结构

```
lib/
  design/          设计令牌（单一来源，禁止页面内硬编码色值）
  widgets/         基础组件（纸感卡片、液态玻璃、五栏导航）
  pages/           各页面
  remote/          服务器接口层（音乐 / 知识库 / AI / 账户 / 内购）
  engine/          排盘引擎
    iztro/         紫微（移植 iztro）
    bazi/          八字
    vedic/         吠陀
    shushu/        25 门术数
  store/           本地状态与缓存
```
