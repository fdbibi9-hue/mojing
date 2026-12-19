# 墨荆（Mojing）静态资源热更新方案 · Flutter + Dart + Rust

本目录是可直接接入 `app-src/`（Flutter 1.7.10+）的完整资源热更新方案：设计文档、Rust FFI 库、Rust 打包运维 CLI、Dart 流程层、Flutter UI 层、脚本、服务端配置与测试。

**硬约束**：只热更静态资源（图片、JSON、文本、音频、配置表）。不下发、不执行任何 Dart 或原生代码；Rust 只提供底层文件原语，不做业务判断。

## 目录

| 路径 | 内容 |
|---|---|
| [docs/01-整体架构.md](docs/01-整体架构.md) | 三层架构图、数据流、仓库/服务端/客户端目录约定 |
| [docs/02-manifest规范与版本策略.md](docs/02-manifest规范与版本策略.md) | manifest 字段与校验、包结构、版本号、灰度、强更、下线 |
| [docs/03-构建集成与权限.md](docs/03-构建集成与权限.md) | Android NDK / iOS / CLI 编译、Flutter 集成、权限清单 |
| [docs/04-安全策略.md](docs/04-安全策略.md) | 校验、防穿越/炸弹、降级保护、更新锁、备份、网络安全、签名扩展 |
| [docs/05-异常容错与日志.md](docs/05-异常容错与日志.md) | 23 种异常与处理、日志分级与导出、崩溃兜底 |
| [docs/06-测试方案.md](docs/06-测试方案.md) | 单元/集成/端到端测试、机型适配注意 |
| [docs/07-服务端与运维.md](docs/07-服务端与运维.md) | 分发、发布、灰度放量、下线、清理、监控 |
| [docs/08-扩展预留与风险.md](docs/08-扩展预留与风险.md) | 必选 vs 可选能力、风险与规避、性能建议 |
| [docs/09-使用示例.md](docs/09-使用示例.md) | 手动检查、启动静默更新、加载验证、命令速查 |
| `rust/mojing_core/` | 共享底层：sha256、安全解压、bsdiff 差分、索引校验、原子切换、清理 |
| `rust/mojing_ffi/` | 产出 A：C ABI 库（`src/lib.rs`、`include/mojing_ffi.h`） |
| `rust/mojing_cli/` | 产出 B：`mojing-res` 打包运维工具 |
| `flutter/mojing_hot_update_core/` | Dart 流程层（纯 Dart）：状态机、策略、下载、持久化、FFI 绑定 |
| `flutter/mojing_hot_update/` | Flutter 层：弹窗、进度、版本页、设置页、ResLoader、启动接入 |
| `examples/main.dart` | App 接入示例 |
| `scripts/` | `build_ffi_android.{sh,ps1}`、`build_ffi_ios.sh`、`build_cli.sh`、`run_tests.{sh,ps1}`、`release_res.sh` |
| `server/` | `nginx-res-v2.conf`、`manifest.example.json`、`res-update-report.route.ts` |

## 快速开始

```bash
# 1. 测试（Rust + Dart + FFI 端到端）
scripts/run_tests.sh

# 2. 编译 Android 库到 App
scripts/build_ffi_android.sh ../app-src

# 3. App 接入：pubspec 加 path 依赖，main() 调用 MojingHotUpdate.init（见 examples/main.dart）

# 4. 发布资源
rust/target/release/mojing-res pack --src res-src --version 2026.12.18.1 --out publish \
  --base-url https://your-server.example/res/v2 --min-app 1.7.10 --rollout 10 --note "zh-CN=新增词条"
rust/target/release/mojing-res verify --out publish
```

## 与现有线上方案的关系

线上 1.7.10 读取 `/res/latest.json` + `/res/mojing-res-2026.12.17.1.zip`。本方案使用独立路径 `/res/v2/`，**不修改旧文件**，旧客户端不受影响。新客户端发版并普及后再停用旧路径。服务器配置与发布均需按项目约定先经用户确认。
