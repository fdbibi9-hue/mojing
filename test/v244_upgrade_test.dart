/// v2.4.4 验收测试：综合页单人命盘绑定、14 套典籍资料库解析、清理缓存保护登录态与记录、版本与日志规范。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/comprehensive_page.dart';
import 'package:mojing_app/pages/profile_page.dart';
import 'package:mojing_app/remote/knowledge_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/cache_manager.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:mojing_app/widgets/comprehensive_insight_cards.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _personA = BirthInfo(
  year: 1990,
  month: 5,
  day: 17,
  hour: 5,
  gender: 'male',
  name: '青木',
);

const _personB = BirthInfo(
  year: 1996,
  month: 11,
  day: 8,
  hour: 10,
  gender: 'female',
  name: '素月',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MjColors.apply(MjThemeStyle.ink);
  });

  test('版本号升级至 2.4.6+2000040 且更新日志无内部术语', () {
    expect(kAppVersion, '2.7.3');
    expect(kAppBuildNumber, 2000052);
    expect(kChangelog.first.version, '2.7.3');
    final joined = kChangelog.first.items.join(' ');
    for (final forbidden in ['nginx', '运维', '服务器', '内网', '接口', '热更']) {
      expect(joined.contains(forbidden), isFalse, reason: '不应包含内部词 $forbidden');
    }
  });

  test('典籍资料库内置全部 14 套（西玄 6 套 + 东玄 8 套）并正确解析列表响应', () {
    expect(kDatasetSets, hasLength(14));
    expect(kDatasetSets.where((e) => e.category == '西玄').length, 6);
    expect(kDatasetSets.where((e) => e.category == '东玄').length, 8);

    final parsed = KnowledgeApi.parseMetaList({
      'datasets': [
        {
          'id': 'western_astro',
          'name': '古典与现代西洋占星',
          'en': 'WESTERN ASTROLOGY',
          'category': '西玄',
          'icon': '星',
          'chunkCount': 8,
        },
        {
          'id': 'runes',
          'name': '北欧卢恩 24 符文',
          'en': 'ELDER FUTHARK RUNES',
          'category': '西玄',
          'icon': '符',
          'chunkCount': 4,
        },
      ],
    });
    expect(parsed, hasLength(2));
    expect(parsed.first.id, 'western_astro');
    expect(parsed.first.category, '西玄');
    expect(parsed.first.chunkCount, 8);
  });

  test('缓存管理器统计、格式化与清理正确，且保留登录态与排盘记录', () async {
    expect(MjCacheManager.formatBytes(0), '0 B');
    expect(MjCacheManager.formatBytes(512), '512 B');
    expect(MjCacheManager.formatBytes(2048), '2.0 KB');
    expect(MjCacheManager.formatBytes(3 * 1024 * 1024), '3.0 MB');

    SharedPreferences.setMockInitialValues({
      'mj.token': 'keep-me-token',
      'mj.cachedUser': '{"id":"u1"}',
      'mj.themeStyle': 'ink',
    });

    final tmp = await Directory.systemTemp.createTemp('mj_cache_tmp_');
    final sup = await Directory.systemTemp.createTemp('mj_cache_sup_');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
      if (await sup.exists()) await sup.delete(recursive: true);
    });

    await File('${tmp.path}/temp1.bin').writeAsBytes(List.filled(1024, 7));
    final knowDir = await Directory('${sup.path}/knowledge').create();
    await File('${knowDir.path}/tarot.json').writeAsBytes(List.filled(2048, 9));

    final before = await MjCacheManager.measureCacheBytes(
      tempDir: tmp,
      supportDir: sup,
    );
    expect(before, 3072);

    final freed = await MjCacheManager.clearCache(
      tempDir: tmp,
      supportDir: sup,
      clearImageCache: false,
    );
    expect(freed, 3072);

    final after = await MjCacheManager.measureCacheBytes(
      tempDir: tmp,
      supportDir: sup,
    );
    expect(after, 0);

    // 验证登录态与主题完全保留
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mj.token'), 'keep-me-token');
    expect(prefs.getString('mj.cachedUser'), '{"id":"u1"}');
    expect(prefs.getString('mj.themeStyle'), 'ink');
  });

  testWidgets('综合页未排盘时不渲染三大模块；选定命主后严格按单人渲染并支持切换', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // 1. 空态：不渲染雷达/罗盘/大运节点
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const ComprehensivePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('先有一张命盘'), findsOneWidget);
    expect(find.byType(ResonanceRadarChart), findsNothing);
    expect(find.text('三盘共振 · 命理雷达'), findsNothing);
    expect(find.text('今日决策罗盘 · 问事速断'), findsNothing);
    expect(find.text('人生大运关键节点速览'), findsNothing);

    // 2. 排入两位命主：默认绑定最新命主，并可切换另一位命主
    final state = AppState();
    await state.rememberBirth(_personA);
    await state.rememberBirth(_personB);

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const ComprehensivePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('当前人物（切换即全页同步）'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('comp-expand-compare')));
    await tester.tap(find.byKey(const ValueKey('comp-expand-compare')));
    await tester.pump();
    expect(find.textContaining('命主 · 素月 · 1996-11-08 · 女'), findsNWidgets(3));

    // 点击切换到青木
    await tester.tap(find.text('青木 · 1990-5-17').first);
    await tester.pump();
    expect(find.textContaining('命主 · 青木 · 1990-05-17 · 男'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('我的页面展示清理缓存入口与实时大小', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: MjTheme.build(),
        home: MjPerfScope(
          flags: PerfFlags.fallback,
          child: AppScope(state: AppState(), child: const ProfilePage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('profile-clear-cache')), findsOneWidget);
    expect(find.text('清理缓存'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });
}
