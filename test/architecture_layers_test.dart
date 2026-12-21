/// 分层解耦边界守卫：防止 UI / 数据 / 网络层再出现反向依赖。
///
/// 分层规则（从底到顶）：
///   core（配置 / 资源契约）→ domain（纯模型）→ engine / data（本地引擎与静态数据）
///   → remote（网络实现）→ state / music / update（应用状态与能力）→ widgets → pages → startup/main
///
/// 个别已论证的横向依赖（如 data → engine 取类型、state → design 应用主题令牌）不在禁列，
/// 但任何 UI 层被下层反向引用都会让本测试直接失败。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const Map<String, Set<String>> _forbiddenImports = {
  'core': {
    'domain',
    'data',
    'engine',
    'design',
    'remote',
    'state',
    'update',
    'music',
    'widgets',
    'pages',
    'startup',
  },
  'domain': {
    'pages',
    'widgets',
    'remote',
    'state',
    'update',
    'design',
    'data',
    'engine',
    'music',
    'startup',
  },
  'design': {
    'pages',
    'widgets',
    'remote',
    'state',
    'update',
    'data',
    'engine',
    'music',
    'startup',
  },
  'data': {
    'pages',
    'widgets',
    'remote',
    'state',
    'update',
    'design',
    'music',
    'startup',
  },
  'engine': {
    'pages',
    'widgets',
    'remote',
    'state',
    'update',
    'design',
    'music',
    'startup',
  },
  'remote': {
    'pages',
    'widgets',
    'state',
    'update',
    'design',
    'engine',
    'data',
    'music',
    'startup',
  },
  'music': {
    'pages',
    'widgets',
    'state',
    'update',
    'design',
    'engine',
    'data',
    'startup',
  },
  'state': {'pages', 'widgets', 'update', 'startup'},
  'update': {'pages', 'widgets', 'state', 'startup'},
  'widgets': {'pages', 'startup'},
};

void main() {
  test('lib 分层依赖方向守卫：下层不得反向依赖上层', () {
    final libDir = Directory('lib').absolute;
    expect(libDir.existsSync(), isTrue, reason: '请在仓库根目录运行 flutter test');

    final violations = <String>[];
    final importRe = RegExp(
      r'''^(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );

    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final rel = entity.path
          .substring(libDir.path.length + 1)
          .replaceAll('\\', '/');
      final parts = rel.split('/');
      if (parts.length < 2) continue;
      final fromLayer = parts.first;
      final forbidden = _forbiddenImports[fromLayer];
      if (forbidden == null) continue;

      final src = entity.readAsStringSync();
      for (final m in importRe.allMatches(src)) {
        final uri = m.group(1)!;
        String? targetRel;
        if (uri.startsWith('package:mojing_app/')) {
          targetRel = uri.substring('package:mojing_app/'.length);
        } else if (!uri.contains(':')) {
          final resolved = File('${entity.parent.path}/$uri').uri
              .normalizePath()
              .toFilePath();
          if (resolved.startsWith(libDir.path + Platform.pathSeparator)) {
            targetRel = resolved
                .substring(libDir.path.length + 1)
                .replaceAll('\\', '/');
          }
        }
        if (targetRel == null) continue;
        final targetLayer = targetRel.split('/').first;
        if (forbidden.contains(targetLayer)) {
          violations.add('lib/$rel → $uri（$fromLayer 不得依赖 $targetLayer）');
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason: '发现反向依赖，请通过 core/domain 契约或回调注入解耦：\n${violations.join('\n')}',
    );
  });
}
