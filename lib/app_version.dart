/// 客户端版本的唯一来源。
///
/// 为什么要集中：`pubspec.yaml` 的 version、User-Agent、关于页兜底文案、
/// 更新比对失败时的回退版本，四处各写一份就会出现「包是 1.1.8、UA 还写 1.1.0」
/// 这种对不上的情况——服务器日志按 UA 排查问题时会直接误导人。
///
/// 发版时**只改这一处 + pubspec.yaml**，其余全部引用这里。
library;

import 'dart:io' show Platform;

/// 版本名，与 `pubspec.yaml` 的 `version:` 冒号前一致。
const String kAppVersion = '2.2.10';

/// 版本号（versionCode），与 `pubspec.yaml` 的 `+` 后一致。
const int kAppBuildNumber = 2000030;

/// 所有出站请求统一的 UA。
///
/// 服务器侧 UA 白名单可识别 `MojingApp` 前缀，
/// 后面跟版本号便于在日志里区分客户端版本。
final String kUserAgent =
    'MojingApp/$kAppVersion (Flutter; ${Platform.isWindows ? 'Windows' : Platform.isMacOS ? 'macOS' : Platform.isIOS ? 'iOS' : 'Android'})';
