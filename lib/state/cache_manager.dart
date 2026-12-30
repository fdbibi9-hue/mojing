/// 本机缓存统计与安全清理。
///
/// 仅清理临时目录与可重建的本地缓存（典籍缓存、黄历缓存、音频缓存与内存图片缓存），
/// 绝对保留登录态、Token、mj.cachedUser、已排命盘记录、主题与基础设置。
library;

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

class MjCacheManager {
  const MjCacheManager._();

  /// 应用支持目录下可安全清理的非核心子目录。
  static const List<String> _cacheSubdirs = [
    'knowledge',
    'almanac',
    'music_cache',
    'http_cache',
  ];

  static Future<Directory?> _resolveTempDir(Directory? override) async {
    if (override != null) return override;
    try {
      return await getTemporaryDirectory();
    } catch (_) {
      return null;
    }
  }

  static Future<Directory?> _resolveSupportDir(Directory? override) async {
    if (override != null) return override;
    try {
      return await getApplicationSupportDirectory();
    } catch (_) {
      return null;
    }
  }

  static Future<int> _dirBytes(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return total;
  }

  static Future<int> _deleteChildren(Directory dir) async {
    if (!await dir.exists()) return 0;
    var freed = 0;
    try {
      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        try {
          if (entity is File) {
            final len = await entity.length();
            await entity.delete();
            freed += len;
          } else if (entity is Directory) {
            final len = await _dirBytes(entity);
            await entity.delete(recursive: true);
            freed += len;
          }
        } catch (_) {}
      }
    } catch (_) {}
    return freed;
  }

  /// 统计当前可清理缓存的总字节数。
  static Future<int> measureCacheBytes({
    Directory? tempDir,
    Directory? supportDir,
  }) async {
    var total = 0;
    final tmp = await _resolveTempDir(tempDir);
    if (tmp != null) {
      total += await _dirBytes(tmp);
    }
    final sup = await _resolveSupportDir(supportDir);
    if (sup != null) {
      for (final sub in _cacheSubdirs) {
        total += await _dirBytes(Directory('${sup.path}/$sub'));
      }
    }
    return total;
  }

  /// 清理临时文件、非核心本地缓存与内存图片缓存，返回本次释放的字节数。
  /// 不触碰 SharedPreferences（登录态、Token、已排命盘、主题与设置全部保留）。
  static Future<int> clearCache({
    Directory? tempDir,
    Directory? supportDir,
    bool clearImageCache = true,
  }) async {
    var freed = 0;
    final tmp = await _resolveTempDir(tempDir);
    if (tmp != null) {
      freed += await _deleteChildren(tmp);
    }
    final sup = await _resolveSupportDir(supportDir);
    if (sup != null) {
      for (final sub in _cacheSubdirs) {
        final d = Directory('${sup.path}/$sub');
        if (await d.exists()) {
          freed += await _deleteChildren(d);
        }
      }
    }
    if (clearImageCache) {
      try {
        final imgCache = PaintingBinding.instance.imageCache;
        imgCache.clear();
        imgCache.clearLiveImages();
      } catch (_) {}
    }
    return freed;
  }

  /// 友好格式化字节大小（0 B / 12.4 KB / 3.2 MB / 1.1 GB）。
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const kb = 1024;
    const mb = 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    if (bytes < kb) return '$bytes B';
    if (bytes < mb) return '${(bytes / kb).toStringAsFixed(1)} KB';
    if (bytes < gb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }
}
