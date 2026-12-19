# 02 · manifest.json 规范、版本号、灰度与强更

清单由 `mojing-res pack` 生成和维护（**不要手改**；需要调整用 `rollout / disable / enable / force / expire / set-min` 子命令）。客户端解析代码：`flutter/mojing_hot_update_core/lib/src/manifest.dart`；CLI 模型：`rust/mojing_cli/src/manifest.rs`。完整示例：[`server/manifest.example.json`](../server/manifest.example.json)。

地址：`https://your-server.example/res/v2/manifest.json`。

## 2.1 顶层字段

| 字段 | 类型 | 必填 | 用途 | 校验规则（客户端不满足则整份清单作废，本次不更新） |
|---|---|---|---|---|
| `schemaVersion` | int | 是 | 清单结构版本 | 必须 = 1（客户端只认识的版本；结构不兼容升级时改新路径） |
| `app` | string | 是 | 应用标识 | 必须 = `mojing`，防止错发其他 App 的清单 |
| `channel` | string | 否 | 渠道（prod / beta） | 仅展示/统计 |
| `updatedAt` | RFC3339 | 否 | 清单生成时间 | 合法时间 |
| `minResourceVersion` | version | 否 | **资源版本下限（降级保护）** | 合法版本号；低于它的版本不安装，已生效的低版本触发回滚 |
| `disabledVersions` | string[] | 否 | 已下线版本集合 | 命中的版本不安装；若为当前生效版本则回滚 |
| `releases` | Release[] | 是 | 发布列表 | 版本唯一；客户端按版本号降序处理 |
| `signature` | object | 否 | **可选扩展**：清单签名 | 见 04 安全策略 §4.6 |

## 2.2 Release 字段

| 字段 | 类型 | 必填 | 用途 | 校验规则 |
|---|---|---|---|---|
| `resourceVersion` | version | 是 | 资源版本 | 合法版本号；同清单唯一；必须 > 当前生效版本才会安装 |
| `minAppVersion` | version | 是 | 兼容最低 App 版本 | App 版本 ≥ 它才安装 |
| `maxAppVersion` | version | 否 | 兼容最高 App 版本 | App 版本 ≤ 它才安装（资源结构大改时封顶旧资源） |
| `publishedAt` | RFC3339 | 是 | 发布时间 | 合法时间 |
| `expiresAt` | RFC3339 | 否 | 过期时间 | 当前时间 ≥ 它则不再安装（已安装的不强制回滚） |
| `disabled` | bool | 否 | 下线标记 | true 则不安装；已生效则回滚 |
| `forceUpdate` | bool | 否 | 强制更新 | 见 §2.6 |
| `rollout.percent` | 0–100 | 是 | 灰度比例 | 越界则清单作废 |
| `rollout.salt` | string | 是 | 灰度盐 | 默认 = 版本号；修改会重新洗牌命中设备 |
| `rollout.allowDevices` | string[] | 否 | 白名单（内测设备 id） | 命中直接放行 |
| `rollout.denyDevices` | string[] | 否 | 黑名单 | 命中直接拒绝（优先于白名单） |
| `notes` | {lang: text} | 否 | 多语言更新说明 | 取值顺序：完整 locale → 语言 → zh-CN → 任意 |
| `full.url` | https URL | 是 | 全量包地址 | 必须 https（调试可 `allowHttp`） |
| `full.size` | int | 是 | 包字节数 | > 0；下载长度、Content-Range 总长、Rust 校验三处比对 |
| `full.sha256` | hex64 | 是 | 包哈希 | 64 位 hex；Rust 下载后校验 |
| `full.fileCount` | int | 是 | 包内资源文件数 | 展示/统计 |
| `full.unpackedSize` | int | 是 | 解压后总字节 | 计算磁盘需求，同时作为 **解压上限**（+4 MiB 余量）防炸弹 |
| `patches[].fromVersion` | version | 是 | 差分基线版本 | 必须 < 本 release 版本；只有当前 active 恰好等于它才使用 |
| `patches[].url/size/sha256` | — | 是 | 差分包信息 | 同全量包规则 |

## 2.3 包内结构（由 CLI 生成，客户端由 Rust 校验）

全量包 `mojing-res-<ver>.zip`：

```
cfg/terms.json, img/..., audio/..., ...   资源文件（任意层级）
_index.json                               {format:1, version, fileCount, totalSize, files:[{path,size,sha256}]}
```

差分包 `mojing-res-<from>-to-<to>.patch.zip`：

```
_diff.json     {format:1, fromVersion, toVersion, ops:[{op:add|patch|delete, path, ...}]}
_index.json    目标版本完整索引（合并后逐文件严格校验）
data/<n>       add 的完整文件 / patch 的 bsdiff 补丁
```

zip 写入是确定性的（排序、固定时间戳、固定权限），同一目录重复打包得到相同 sha256。

## 2.4 版本号规范

- 格式：点分数字 1–6 段，每段 ≤ 9 位；可带 `-预发布` 与 `+构建`。正则：`^\d{1,9}(\.\d{1,9}){0,5}(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$`
- **App 版本**：语义化版本 `MAJOR.MINOR.PATCH`（现为 `1.7.10`，versionCode 另计）。
- **资源版本**：沿用线上约定 `YYYY.MM.DD.N`（如 `2026.12.17.1`），同日多次发布递增 N。它同样满足上面的规则，可与语义化版本用同一比较算法。
- 比较算法（Dart `compareVersions` 与 Rust `cmp_version` 一致）：逐段数值比较，缺省段视为 0（`1.8 == 1.8.0`）；带预发布 < 正式版；忽略 `+build`。
- 约束：CLI 拒绝发布 ≤ 已发布最大版本的新版本；**禁止复用版本号**（与现有发版约定一致）。

## 2.5 灰度策略实现

1. 设备 id：首次启动生成 16 字节随机数（`UpdateStore.deviceId`），只用于分桶，不含任何个人信息。
2. 分桶：`bucket = u32_be(sha256("<salt>:<deviceId>")[0..4]) % 100`，sha256 由 Rust `mj_sha256_text` 计算（Dart 不实现哈希）。
3. 判定顺序：`denyDevices` → `allowDevices` → `bucket < percent`。
4. 放量：`mojing-res rollout --version V --percent 5|20|50|100`，同一 salt 下扩大比例时已命中设备保持命中（单调放量）。
5. 换 salt 会重新洗牌，一般只在重新灰度时使用。
6. 未命中当前最新版本的设备会继续寻找**次新的已全量版本**（策略按版本降序找第一个"可用且命中"的 release），不会卡在老版本。

## 2.6 强制更新逻辑

- `forceUpdate=true` 表示该版本修复了严重的资源错误（如错误释义）。
- 若 当前版本 < 某 force 版本 ≤ 目标版本，则 `plan.force=true`（跨版本也不会漏掉强更）。
- force 效果：
  - 静默流程：**无视「自动静默更新」开关**直接在允许的网络下应用；
  - 手动/弹窗：对话框不可关闭、无「稍后」与「暂停」；
  - 流量：仍遵守移动网络确认（不偷跑流量）。
- force 不等于"阻断 App 使用"：资源热更失败时 App 仍使用旧资源/内置资源运行。

## 2.7 下线与降级字段的客户端行为

| 情形 | 客户端行为 |
|---|---|
| 新版本 `disabled` 或在 `disabledVersions` | 不安装 |
| **当前生效**版本被下线 | `rollback`：回到最近一个有效备份；若备份也无效/被下线/低于下限/不高于内置 → 恢复内置 |
| 当前生效版本 < `minResourceVersion` | 同上 |
| 当前生效版本的 release 与 App 版本不兼容 | 同上 |
| 回滚后再次判定 | 如有更高可用版本，正常提示更新 |
