/// 热更资源文本读取——核心资源契约。
///
/// 数据层（`data/`）与设计令牌（`design/`）只依赖这里；
/// 真正的资源目录由更新模块在初始化时注入（`registerHotResourceDirProvider`），
/// 避免核心/数据/设计层反向依赖 `update/`。
library;

import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

typedef HotResourceDirProvider = Future<Directory?> Function();

HotResourceDirProvider? _dirProvider;

/// 由更新层在启动时注入「当前生效的热更资源目录」读取器。
void registerHotResourceDirProvider(HotResourceDirProvider provider) {
  _dirProvider = provider;
}

/// 读取热更资源里的文本文件；热更没有该文件时回退到内置 assets。
///
/// 目前用于提示词与本地索引；知识库正文仍走服务器接口，
/// 放进资源包只是为了让「断网时也能看到目录」。
Future<String?> readHotText(String relativePath) async {
  try {
    final dir = await _dirProvider?.call();
    if (dir != null) {
      final f = File(p.join(dir.path, relativePath));
      if (await f.exists()) return await f.readAsString();
    }
  } catch (_) {
    // 资源目录读取失败不阻塞，回退内置资源
  }
  try {
    return await rootBundle.loadString(
      relativePath.startsWith('assets/')
          ? relativePath
          : 'assets/$relativePath',
    );
  } catch (_) {
    return null;
  }
}
