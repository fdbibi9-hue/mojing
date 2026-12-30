# 排盘引擎 Dart 移植方案

> 目标：把现有 TypeScript 排盘引擎移植为 Dart，行为与网页版**逐字段一致**。
> 验收方式：用 64 个黄金样本对拍，任一字段不一致即失败。

## 一、依赖替代结论（已核实，2026-12-13）

| 现有依赖 | 使用情况 | Dart 侧方案 | 结论 |
|---|---|---|---|
| `lunar-javascript` ^1.7.3 | 14 个文件在用（农历、节气、干支） | **`lunar: ^1.7.9`** — 6tail 官方 Flutter 版，MIT，14.1k 下载 | ✅ 直接替换 |
| `astronomy-engine` ^2.1.19 | package.json 里有，**0 个文件引用**（死依赖） | `astro_ephemeris: ^2.1.19` — Astronomy Engine 的 Dart 移植，版本对齐 | ✅ 顺带补上 |
| `circular-natal-horoscope-js` ^1.1.0 | 4 个文件（`vedic-local.ts`、`qizheng.ts`、`qizheng-bu.ts`、`astro.ts`） | **无 Dart 移植**。用 `astro_ephemeris` 的黄经 + 宫位能力替代 | ⚠️ 需重写这 4 处 |
| `iztro` ^2.5.8 | **仅 1 个文件**引用（`lib/ziwei/algorithm.ts`） | `dart_iztro` 只到 2.5.3，**发布者未验证、一年零提交、依赖 dio/http/shared_preferences/web** | ❌ 不用，**直接移植 iztro 源码**（MIT） |
| `html2canvas` ^1.4.1 | 0 个文件引用（死依赖） | 不需要 | 🗑️ 丢弃 |

## 二、真正要重写的量

不是 24,700 行。`lib/` 总量里含服务端与桥接代码：

| 目录 | 行数 | 是否要移植 |
|---|---|---|
| `lib/ziwei` | **7,485** | ✅ 核心，全部移植 |
| `lib/shushu` | **4,087** | ✅ 25 个术数门类，全部移植 |
| `lib/bazi` | ~1,000 | ✅ 四柱与大运 |
| `lib/v4` | ~600 | ⚠️ 客户端只要 `remote.dart`（走服务端 API） |
| `lib/ai` / `lib/api` / `lib/client` | ~6,000 | ❌ 服务端/桥接，不移植 |

**净重写量约 1.3 万行 Dart。**

## 三、移植顺序（按依赖倒序，每步都能对拍）

1. **地基**：`lunar` 封装（农历转换、节气、干支）→ 对齐 `lib/ziwei/lunar-date.ts`、`lunar-solar.ts`
2. **真太阳时**：`true-solar-time.ts`、`dst-cn.ts`、`clock-adjust.ts`（中国夏令时 1986–1991 有特殊规则，历史踩过坑）
3. **紫微核心**：`generateChart`（命宫/身宫/五行局/紫微位/十四主星/辅星/四化/大限/空宫借星）
4. **格局判定**：`patterns*.ts`（27 条，含"可实现/无解/存疑"分类）
5. **八字**：`lib/bazi/calc.ts` + `brief.ts` + `reverse.ts`
6. **二十五门术数**：`lib/shushu/*.ts` 逐个移植（奇门、六壬、太乙、六爻、梅花、金口、皇极、玄空、七政、灵签…）
7. **吠陀**：`vedic-local.ts` 用 `astro_ephemeris` 重写

## 四、黄金样本（验收红线）

位置：`/opt/mojing-golden-20261212/structured/`

- `golden-ziwei.json` — **64 个用例**，输入 → 输出完整对照
- 覆盖：时辰全 12 档 / 性别×阴阳年 / 节气交界 / 子时换日 / 闰月×3 策略 / 年份边界 1950–2026 / 闰年 2-29 / 五行局 2–6 / 真太阳时 4 个经度
- 五行局覆盖：2 / 3 / 4 / 5 / 6 全覆盖
- 四化覆盖：禄 / 权 / 科 / 忌 全覆盖

**对拍方式**：Dart 侧跑同一批输入，输出 `toJson()` 与 `output` 逐字段 diff。
任何字段不同都算回归失败，不允许"相差不大"。

## 五、从 TS 版继承的硬约束（不要「优化」掉）

1. **非法输入必须抛错**，不允许静默排错盘：
   - `hour` 必须是 0–11 整数
   - `gender` 只能是 `male` / `female`（TS 版注释：任何非 male 值都会被静默当成女，排出错盘）
   - 公历日期必须真实存在（2 月 30 日、非闰年 2 月 29 日必须拒绝；iztro 会顺延成下月初而不报错）
2. **闰月默认 `split`**（月中分界），与 TS 版 `DEFAULT_LEAP_MONTH` 一致。倪师派 `next-month` 可通过流派选择切换。
3. **空宫借对宫主星**必须结构化输出（`isEmpty` / `borrowedFromBranch` / `borrowedStars`），不能让文案层从文本反查。
4. **宫干自化**（`selfSihua`）是倪师体系核心，不能省。

## 六、v4.0 数据集：走服务端，不打包

- 数据本体：`/opt/ziwei-data/v4/raw/` — 77 个 `year-YYYY.jsonl.zst`，共 **155MB**（解压 56.6GB，674,976 张命盘 × 13 维）
- 客户端只调 `/api/v4/lookup?year=&month=&day=&hour=&gender=`
- 本地只缓存查过的那一条（`v4-cache` 逻辑照搬）
- **离线时 v4 提示需联网**，不做本地兜底——与现有行为一致
- 许可 CC BY 4.0，**必须保留来源标注**（`V4_SOURCE.attribution`）；解读里引用的倪师原话属 CC BY-NC-SA 4.0，禁商用

## 七、其余资产全部打包

| 资产 | 大小 | 去向 |
|---|---|---|
| 字体 `ZWSansSC` / `ZWWenKai` | 3.9M | `assets/fonts/` |
| 音乐 | 14M | `assets/music/` |
| 术数数据集 | 4.1M | `assets/datasets/` |
| 紫微知识库 | 412K | `assets/datasets/ziwei/` |
| 倪海厦资料 | 116K | `assets/nihai/` |
| 古籍原典 | 48K | `assets/classics/` |
| 排盘算法（Dart） | — | 编译进包 |

合计约 23MB，小于现有 APK 的 30MB。

## 八、包名与签名（发布必须遵守）

- 包名保持 **`com.mojing.app`**
- 签名用 **`mojing-release-v100.jks`**（alias `mojingv100`，口令 `<签名口令不入库，见服务器本地 secrets>`）
- 证书 SHA-256 必须是 `468b0770ec15f2b8bb6993b5625cfbc69d28cef8effcb681f0d102aab98df195`
- 用错密钥会导致线上用户**无法覆盖升级、必须卸载重装**。
  `build-apk.sh` 已加指纹护栏，不匹配直接中止构建。
