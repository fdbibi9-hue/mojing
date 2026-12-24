# 功能矩阵：网页版 → Flutter 映射

> 基线：网页版 **53 个路由 + 55 个组件**（2026-12-13 导出）。
> 原则：**除音乐 / AI 模型 / 知识库走服务器，其余全部在 Flutter 本地实现。**
> 任何一行"未开始"都必须有对应落地，不允许静默丢失。

状态标记：`✅ 已完成` / `🔨 进行中` / `⬜ 未开始`

---

## 一、入口与主导航（4）

| 网页路由 | 功能 | 归属 | Flutter | 状态 |
|---|---|---|---|---|
| `page.tsx` | 主页：三盘立命三行索引、开始排盘、站内概览、上次排盘 | 本地 | `pages/home_page.dart` | ✅ |
| `catalog` | 术数目录：全部术数体系 + 可直接排盘入口 | 本地 | `pages/catalog_page.dart` | ⬜ |
| `shushu` | 术数工作台（ShushuWorkbench，786 行） | 本地 | `pages/shushu_workbench_page.dart` | ⬜ |
| `comprehensive` | 综合：人生 K 线等聚合容器 | 本地 | `pages/comprehensive_page.dart` | ⬜ |

## 二、三大主盘排盘（3）

| 网页路由 | 功能 | 归属 | Flutter 引擎 | 状态 |
|---|---|---|---|---|
| `chart` | 紫微斗数命盘（12 宫、十四主星、四化、大限） | **本地** | `engine/iztro/` | 🔨 骨架完成 |
| `bazi` + `bazi/chart` | 子平八字排盘（四柱、十神、大运） | **本地** | `engine/bazi/` | ⬜ |
| `vedic` + `vedic/chart` | 吠陀占星（恒星黄道、二十七宿、大运） | **本地** | `engine/vedic/`（用 astro_ephemeris） | ⬜ |

## 三、25 门术数（25）

| 网页路由 | 术数 | 来源 | 状态 |
|---|---|---|---|
| `astrology` | 西洋占星 | `lib/shushu/astro.ts`（137 行） | ⬜ |
| `bazhai` | 八宅 | `lib/shushu/misc.ts` | ⬜ |
| `bazi-reverse` | 八字反推 | `lib/bazi/reverse.ts` | ⬜ |
| `buqua` | 卜卦 | `lib/shushu/buqua` | ⬜ |
| `daliuren` | 大六壬 | `lib/shushu/daliuren.ts`（339 行） | ⬜ |
| `dream` | 解梦 | `lib/shushu/misc.ts` | ⬜ |
| `heming` | 合盘 | `lib/shushu/heming` | ⬜ |
| `huangji` | 皇极经世 | `lib/shushu/huangji.ts` | ⬜ |
| `huangli` | 黄历 | `lib/shushu/huangli` | ⬜ |
| `jinkou` | 金口诀 | `lib/shushu/jinkou.ts`（104 行） | ⬜ |
| `lenormand` | 雷诺曼 | `lib/shushu/cards.ts` | ⬜ |
| `lingqian` | 灵签 | `lib/shushu/lingqian*.ts`（5 个文件） | ⬜ |
| `liuyao` | 六爻 | `lib/shushu/liuyao.ts`（249 行） | ⬜ |
| `mbti` | MBTI | `lib/shushu/mbti.ts` | ⬜ |
| `meihua` | 梅花易数 | `lib/shushu/meihua.ts`（125 行） | ⬜ |
| `qimen` | 奇门遁甲 | `lib/shushu/qimen.ts`（239 行） | ⬜ |
| `qizheng` | 七政四余 | `lib/shushu/qizheng.ts`（278 行） | ⬜ |
| `qizheng-bu` | 七政补 | `lib/shushu/qizheng-bu.ts`（260 行） | ⬜ |
| `taiyi` | 太乙神数 | `lib/shushu/taiyi.ts`（401 行） | ⬜ |
| `tarot` | 塔罗 | `lib/shushu/cards.ts` | ⬜ |
| `wuyun` | 五运六气 | `lib/shushu/misc.ts` | ⬜ |
| `xiangshu` | 相术（面相手相） | `lib/shushu/xiangshu.ts` | ⬜ |
| `xiangtu` | 相图 | `lib/shushu/xiangtu` | ⬜ |
| `xiaoliuren` | 小六壬 | `lib/shushu/misc.ts` | ⬜ |
| `xuankong` | 玄空飞星 | `lib/shushu/xuankong.ts`（134 行） | ⬜ |

## 四、知识库（9）— **全部走服务器**

| 网页路由 | 功能 | 接口 | 状态 |
|---|---|---|---|
| `knowledge` | 知识库首页：术数总库、六卡、十四主星、十三宫位 | `/api/knowledge/*` | ⬜ |
| `knowledge-bases` | 术数总库 | 同上 | ⬜ |
| `knowledge-datasets` | 资料总目六卡 | `/api/knowledge/dataset` | 🔨 `remote/knowledge_api.dart` |
| `knowledge/[star]/[topic]` | 十四主星 × 专题 | 同上 | ⬜ |
| `library` | 古籍原典 | `/api/knowledge/*` | ⬜ |
| `library/[book]` | 单本古籍 | 同上 | ⬜ |
| `library/[book]/[chapter]` | 古籍章节 | 同上 | ⬜ |
| `library/search` | 古籍检索 | 同上 | ⬜ |
| `nihai` | 倪海厦资料（NihaiViewer 444 行） | 服务器 | ⬜ |

> 注：倪师原话属 **CC BY-NC-SA 4.0，禁商用**，展示时不得与可商用内容混排。

## 五、账户与商业化（6）

| 网页路由 | 功能 | 归属 | 状态 |
|---|---|---|---|
| `me` | 我的：账户、离线资源包、软件与更新、软件信息、系统画质 | 本地 UI + `/api/auth/*` | ⬜ |
| `points` | 积分：极简、数量对齐、**内购入口** | 本地 UI + `/api/points` + 内嵌发卡页 | 🔨 `pages/purchase_page.dart` |
| `models` | 模型选择器 | **服务器** `/api/models`（18 条） | ⬜ |
| `v4` | v4.0 数据参考（674,976 张命盘 × 13 维） | **服务器** `/api/v4/lookup` | ⬜ |
| `preview` | 预览 | 本地 | ⬜ |
| `auth/confirm` / `auth/reset` | 邮箱确认 / 重置密码 | 本地 UI + `/api/auth/*` | ⬜ |

## 六、合规（2）

| 网页路由 | 功能 | 状态 |
|---|---|---|
| `privacy` | 隐私政策 | ⬜ |
| `terms` | 服务条款 | ⬜ |

## 七、55 个组件 → Flutter 映射

### 已落地（4）
| 组件 | Flutter |
|---|---|
| `BottomNav`（329 行） | `widgets/bottom_nav.dart` ✅ |
| `V5Opening`（108 行，棱镜开屏） | ⬜ 待做 |
| 设计令牌（18 层 CSS） | `design/tokens.dart` ✅ |
| 纸感卡/玻璃卡 | `widgets/surface.dart` ✅ |

### 排盘相关（需本地实现，14）
| 组件 | 行数 | 说明 |
|---|---|---|
| `ChartBoard` | 528 | 命盘 12 宫主视图 |
| `PalaceCell` | — | 单宫 |
| `StarDetailPanel` | 332 | 星曜详情 |
| `ChartSummary` | 265 | 命盘摘要 |
| `BirthForm` | 575 | 出生信息表单（含真太阳时、闰月策略） |
| `BaziChartView` | — | 八字四柱视图 |
| `VedicChartView` | — | 吠陀星盘 |
| `ShushuWorkbench` | 786 | 术数工作台 |
| `ShushuResultView` / `ShushuSingle` | — | 术数结果 |
| `PatternsCard` | — | 格局卡（27 条） |
| `FamousPersonCard` | — | 名人命盘 |
| `MethodGlyph` | 263 | 术数门类图标 |
| `AppGlyph` | — | 应用图标 |
| `TimeNav` | — | 时间导航 |

### 解读与 AI（本地 UI + 服务器，5）
| 组件 | 行数 | 说明 |
|---|---|---|
| `InsightPanel` | 1180 | AI 解读主面板（最大组件） |
| `InterpretModeSwitch` | — | 本地/快速/完整三档 |
| `ChatPanel` / `ReadingChat` | 770 | 对话式解读 |
| `InsightHistoryDrawer` | 262 | 解读历史 |
| `ModelPicker` | 318 | 模型选择（数据来自服务器） |

### 账户与商业（4）
`AuthPanel`（1335）、`AuthProvider`、`AuthGate`、`AccountButton` — 登录注册与会话

### 设置与更新（7）
`DeviceOptimizer`、`DevicePerfSetting`（369）、`AppInfo`、`UpdateDialog`、`AndroidUpdater`、`ResourcePackCard`、`WebHotUpdate`

> 注：`DesktopUpdater` 属 Windows 端，**已停止开发，不移植**。

### 媒体与视觉（6）
`MusicPlayer`（1363，服务器流式播放）、`LifeKLine`（289，人生 K 线）、`RollingNumber`、`ScrollIntro`（319）、`PageTransition`、`StarField`

> `StarField`：UI 文档明确"星空已废弃"，**不移植**。

### 分享与提示（5）
`ShareCardCanvas`（300）、`ShareModal`、`PointsToast`、`AgreementModal`、`CatalogDrawer`

### 基础设施（4）
`ThemeProvider`（全局只深色）、`OfflineBridge`（Flutter 不需要）、`PwaRegister`（不需要）、`AtlFoot`

---

## 八、明确不移植的（4）

| 项 | 原因 |
|---|---|
| `DesktopUpdater` / Windows 相关 | Windows 已停止开发 |
| `StarField`（星空背景） | UI 文档：星空/油画全部废弃 |
| `PwaRegister` | Flutter 无 Service Worker |
| `OfflineBridge` | 原为网页版离线补丁，Flutter 原生不需要 |

## 九、验收方式

1. 每个页面截图与网页版对照（版式、配色、字号）。
2. 排盘结果与 64 个黄金样本逐字段对拍（`test/golden_test.dart`）。
3. UI 文档 6.5 节 20 条验收清单逐条勾。
4. 全站禁止蓝色、禁止大圆盘、禁止横屏、导航不可被遮挡。
