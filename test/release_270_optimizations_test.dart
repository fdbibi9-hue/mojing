/// v2.7.0 发版校验：版本与日志、浅色对比度、套餐换算、长文解读操作。
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/pages/purchase_page.dart';
import 'package:mojing_app/widgets/interpret_result.dart';

double _linearize(int channel) {
  final s = channel / 255.0;
  return s <= 0.04045 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}

double _luminance(Color c) {
  final r = (c.r * 255).round();
  final g = (c.g * 255).round();
  final b = (c.b * 255).round();
  return 0.2126 * _linearize(r) + 0.7152 * _linearize(g) + 0.0722 * _linearize(b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _luminance(a);
  final l2 = _luminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

const _chapterText = '''
开篇总述命盘气势，先把整体倾向讲清楚。

一、命宫格局
紫微坐命，三方四正见左辅右弼，做事有主见，也愿意听取身边人的意见。

二、事业财帛
官禄宫与财帛宫互相引动，宜守成中求进，合作前先把约定写清楚。

【流年提示】
今年四化落在迁移宫，外出合作需核对合同，重要决定不要只凭一时感觉。
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('版本号为 2.7.2 / 2000051，日志顶部同步且不含过时音乐搜索积分文案', () {
    expect(kAppVersion, '2.7.4');
    expect(kAppBuildNumber, 2000053);
    expect(kChangelog.first.version, '2.7.4');
    expect(kChangelog.first.date, '2027-01-01');

    final changelogText = kChangelog
        .expand((e) => [e.title, ...e.items])
        .join('\n');
    expect(changelogText.contains('1000 积分'), isFalse);

    final libDir = Directory('lib');
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final src = entity.readAsStringSync();
      expect(
        src.contains('1000 积分'),
        isFalse,
        reason: '${entity.path} 仍含过时的音乐搜索 1000 积分文案',
      );
    }
  });

  test('浅色主题 textMuted 对 inkBase 对比度达标且不含蓝色', () {
    addTearDown(() => MjColors.apply(MjThemeStyle.ink));
    MjColors.apply(MjThemeStyle.light);
    final muted = MjColors.textMuted;
    final base = MjColors.inkBase;
    expect(_contrastRatio(muted, base), greaterThanOrEqualTo(4.5));

    final r = (muted.r * 255).round();
    final g = (muted.g * 255).round();
    final b = (muted.b * 255).round();
    expect(r >= g && g >= b, isTrue, reason: '浅色 textMuted 必须保持暖棕墨灰、零蓝色');
  });

  test('packageUsageSummary 按默认快速 300 / 完整 900 正确换算', () {
    expect(
      packageUsageSummary(1000),
      '约可做 3 次快速解读，或 1 次完整解读',
    );
    expect(
      packageUsageSummary(3000),
      '约可做 10 次快速解读，或 3 次完整解读',
    );
    expect(
      packageUsageSummary(7200),
      '约可做 24 次快速解读，或 8 次完整解读',
    );
    expect(
      packageUsageSummary(14000),
      '约可做 46 次快速解读，或 15 次完整解读',
    );
  });

  testWidgets('多分章长文显示复制本章与回到开头，点击复制本章可写入剪贴板', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MjTheme.build(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: InterpretResultCard(title: '完整解读', text: _chapterText),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('复制本章'), findsWidgets);
    expect(find.byKey(const ValueKey('interpret-copy-chapter-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('interpret-back-to-top')), findsOneWidget);
    expect(find.text('回到开头'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('interpret-copy-chapter-0')));
    await tester.pump();
    expect(copied, isNotNull);
    expect(copied, contains('开篇总述命盘气势'));
    expect(find.text('已复制本章内容'), findsOneWidget);
  });
}
