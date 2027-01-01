/// v2.7.2：iOS 16 与安卓功能 1:1 对齐（零阉割）+ 版本号 2.7.2+2000051。
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/update/apk_downloader.dart';
import 'package:mojing_app/update/app_updater.dart';
import 'package:mojing_app/update/code_update_dialog.dart';
import 'package:mojing_app/widgets/states.dart';
import 'package:mojing_app/widgets/surface.dart';

void main() {
  test('版本号为 2.7.2 / 2000051，与 pubspec、更新日志顶部同步', () {
    expect(kAppVersion, '2.7.4');
    expect(kAppBuildNumber, 2000053);
    expect(kChangelog.first.version, '2.7.4');

    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(
      r'^version:\s*([0-9.]+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(m, isNotNull, reason: 'pubspec.yaml 缺少 version 行');
    expect(m!.group(1), '2.7.4');
    expect(int.parse(m.group(2)!), 2000053);
  });

  test('UpdateManifest 正确解析 platforms.ios.ios16.url / sha256 / size', () {
    final m = UpdateManifest.tryParse({
      'codeVersion': '2.7.2',
      'versionCode': 2000051,
      'resourceVersion': '2026.12.31.1',
      'apkUrl': 'https://example.test/files/mojing.apk',
      'apkUrlArm64': 'https://example.test/files/mojing-arm64.apk',
      'apkSha256Arm64': 'android-sha',
      'platforms': {
        'ios': {
          'ios16': {
            'url':
                'https://cdn.example.test/files/mojing-2.7.2-ios16-unsigned.ipa?v=2.7.2',
            'sha256':
                '0c92fd8ad8635b90b5940280ef89a4b35c3543a1a57cdc9f7125c7064f95f9ab',
            'size': 11192283,
          },
        },
      },
      'notes': '苹果与安卓同步更新',
    });
    expect(m, isNotNull);
    expect(m!.iosIpaUrl,
        'https://cdn.example.test/files/mojing-2.7.2-ios16-unsigned.ipa?v=2.7.2');
    expect(
      m.iosIpaSha256,
      '0c92fd8ad8635b90b5940280ef89a4b35c3543a1a57cdc9f7125c7064f95f9ab',
    );
    expect(m.iosIpaSize, 11192283);
    expect(m.inAppIosUrl, m.iosIpaUrl);
    expect(m.inAppIosSha256, m.iosIpaSha256);
    expect(m.inAppApkUrl, 'https://example.test/files/mojing-arm64.apk');
    expect(m.inAppApkSha256, 'android-sha');
    // 测试运行在 Linux：当前平台直链走安卓 APK。
    expect(m.inAppPackageUrl, m.inAppApkUrl);
    expect(m.inAppPackageSha256, m.inAppApkSha256);
  });

  test('UpdateManifest 在 size 为展示文案时回退到 bytes', () {
    final m = UpdateManifest.tryParse({
      'versionName': '2.7.2',
      'resourceVersion': '2026.12.31.1',
      'platforms': {
        'ios': {
          'ios16': {
            'url': 'https://cdn.example.test/mojing.ipa',
            'sha256': 'deadbeef',
            'size': '10.67 MB',
            'bytes': 11192283,
          },
        },
      },
    });
    expect(m, isNotNull);
    expect(m!.iosIpaUrl, 'https://cdn.example.test/mojing.ipa');
    expect(m.iosIpaSha256, 'deadbeef');
    expect(m.iosIpaSize, 11192283);
  });

  test('kIosSignerSchemes 完整且 buildIosSignerUri 正确编码', () {
    expect(kIosSignerSchemes.map((e) => e.$1).toList(), [
      'TrollStore',
      'SideStore',
      'AltStore',
      '轻松签',
      '全能签',
      'Feather',
    ]);
    expect(kIosSignerSchemes.map((e) => e.$2).toList(), [
      'apple-magnifier://install?url=',
      'sidestore://install?url=',
      'altstore://install?url=',
      'esign://install?url=',
      'gbox://install?url=',
      'feather://install?url=',
    ]);

    const ipa =
        'https://cdn.example.test/files/mojing-2.7.2-ios16-unsigned.ipa?v=2.7.2';
    final encoded = Uri.encodeComponent(ipa);
    expect(
      buildIosSignerUri('apple-magnifier://install?url=', ipa),
      'apple-magnifier://install?url=$encoded',
    );
    expect(
      buildIosSignerUri('sidestore://install?url=', ipa),
      'sidestore://install?url=$encoded',
    );
    expect(encoded, contains('%3A%2F%2F'));
    expect(encoded, contains('%3F'));
  });

  test('Info.plist 含查询 scheme 与相机相册权限，AppDelegate 注册分享通道', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('LSApplicationQueriesSchemes'));
    for (final scheme in [
      'apple-magnifier',
      'sidestore',
      'altstore',
      'esign',
      'gbox',
      'scarlet',
      'feather',
    ]) {
      expect(plist, contains('<string>$scheme</string>'));
    }
    expect(plist, contains('NSCameraUsageDescription'));
    expect(plist, contains('NSPhotoLibraryUsageDescription'));
    expect(plist, contains('NSPhotoLibraryAddUsageDescription'));

    final swift = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(swift, contains('didInitializeImplicitFlutterEngine'));
    expect(swift, contains('com.mojing.app/installer'));
    expect(swift, contains('shareFile'));
    expect(swift, contains('UIActivityViewController'));
    expect(swift, contains('popoverPresentationController'));
    expect(swift, contains('applicationRegistrar.messenger()'));
  });

  test('lib 下 Platform.isAndroid 仅用于安装包桥接，且 iOS 有对等实现', () {
    final hits = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final src = entity.readAsStringSync();
      if (!src.contains('Platform.isAndroid')) continue;
      hits.add(entity.path.replaceAll('\\', '/'));
    }
    expect(hits, isNotEmpty);
    for (final path in hits) {
      expect(
        path.endsWith('lib/update/apk_downloader.dart'),
        isTrue,
        reason: 'Platform.isAndroid 出现在非安装/更新桥接文件: $path',
      );
    }

    final downloader = File('lib/update/apk_downloader.dart').readAsStringSync();
    expect(downloader, contains('kIosSignerSchemes'));
    expect(downloader, contains('buildIosSignerUri'));
    expect(downloader, contains('tryLaunchIosSigner'));
    expect(downloader, contains('shareIosIpa'));
    expect(downloader, contains("fileExtension = 'apk'"));
    expect(downloader, contains("com.mojing.app/installer"));
    expect(downloader, contains("'shareFile'"));

    final dialog = File('lib/update/code_update_dialog.dart').readAsStringSync();
    expect(dialog, contains('tryLaunchIosSigner'));
    expect(dialog, contains('shareIosIpa'));
    expect(dialog, contains("fileExtension: 'ipa'"));
    expect(dialog, contains('iosIpaUrl'));
    expect(dialog, contains('inAppIosUrl'));
    expect(dialog, contains('立即更新'));
    expect(dialog, contains('在浏览器打开下载页'));
    expect(dialog.contains('Platform.isAndroid'), isFalse);
  });

  testWidgets('更新弹窗在双端都展示白话说明与立即更新胶囊', (tester) async {
    MjColors.apply(MjThemeStyle.ink);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeUpdateDialog(
            manifest: const UpdateManifest(
              resourceVersion: '2026.12.31.1',
              codeVersion: '2.7.2',
              versionCode: 2000051,
              apkUrl: 'https://example.test/files/mojing.apk',
              iosIpaUrl:
                  'https://cdn.example.test/files/mojing-2.7.2-ios16-unsigned.ipa',
              iosIpaSha256: 'abc',
              notes: '苹果与安卓同步更新，点立即更新即可',
            ),
            currentVersion: '2.7.1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('发现新版本'), findsOneWidget);
    expect(find.text('v2.7.2'), findsOneWidget);
    expect(find.text('立即更新'), findsOneWidget);
    expect(find.text('稍后'), findsOneWidget);
    expect(find.textContaining('苹果与安卓同步更新'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsOneWidget);
  });

  test('kChangelog.first.version 为 2.7.2，顾客向白话覆盖独立排盘与高级感', () {
    expect(kChangelog.first.version, '2.7.4');
    expect(kChangelog.first.date, '2027-01-01');
    final e272 = kChangelog.firstWhere((e) => e.version == '2.7.2');
    expect(e272.title, contains('33 门术数'));
    final joined = e272.items.join('\n');
    expect(joined, contains('独立排盘'));
    expect(joined, contains('哑光暖金'));
    expect(joined, contains('草稿'));
    expect(joined, contains('iOS 16'));
    expect(joined, contains('知识库'));
    expect(joined, contains('清理缓存'));
    expect(joined, contains('空山'));
  });

  test('墨色与浅色核心色彩零蓝色，浅色 textMuted 对比度达标，玻璃上限为 5', () {
    addTearDown(() => MjColors.apply(MjThemeStyle.ink));
    expect(MjPerf.maxGlassPerPage, 5);

    bool isBlueDominant(Color c) {
      final r = (c.r * 255).round();
      final g = (c.g * 255).round();
      final b = (c.b * 255).round();
      return b > r + 18 && b > g + 12;
    }

    double linearize(int channel) {
      final s = channel / 255.0;
      return s <= 0.04045
          ? s / 12.92
          : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
    }

    double luminance(Color c) {
      final r = (c.r * 255).round();
      final g = (c.g * 255).round();
      final b = (c.b * 255).round();
      return 0.2126 * linearize(r) +
          0.7152 * linearize(g) +
          0.0722 * linearize(b);
    }

    double contrastRatio(Color a, Color b) {
      final l1 = luminance(a);
      final l2 = luminance(b);
      final lighter = math.max(l1, l2);
      final darker = math.min(l1, l2);
      return (lighter + 0.05) / (darker + 0.05);
    }

    for (final style in MjThemeStyle.values) {
      MjTheme.build(style);
      final samples = <String, Color>{
        'inkDeepest': MjColors.inkDeepest,
        'inkBase': MjColors.inkBase,
        'inkCard': MjColors.inkCard,
        'inkRaised': MjColors.inkRaised,
        'goldLine': MjColors.goldLine,
        'goldBright': MjColors.goldBright,
        'textPrimary': MjColors.textPrimary,
        'textSecondary': MjColors.textSecondary,
        'textMuted': MjColors.textMuted,
        'textOnGold': MjColors.textOnGold,
        'jade': MjColors.jade,
        'amber': MjColors.amber,
        'error': MjColors.error,
        'hairline': MjColors.hairline,
        'glassHighlight': MjColors.glassHighlight,
        'btnPrimaryTop': MjColors.btnPrimaryTop,
        'btnPrimaryMid': MjColors.btnPrimaryMid,
        'btnPrimaryBottom': MjColors.btnPrimaryBottom,
        'cinnabar': MjColors.cinnabar,
        'chartUp': MjColors.chartUp,
        'chartDown': MjColors.chartDown,
      };
      for (final e in samples.entries) {
        expect(
          isBlueDominant(e.value),
          isFalse,
          reason: '${style.id}.${e.key} 不得含蓝色倾向: ${e.value}',
        );
      }
    }

    MjColors.apply(MjThemeStyle.light);
    expect(
      contrastRatio(MjColors.textMuted, MjColors.inkBase),
      greaterThanOrEqualTo(4.5),
    );
    final muted = MjColors.textMuted;
    final r = (muted.r * 255).round();
    final g = (muted.g * 255).round();
    final b = (muted.b * 255).round();
    expect(r >= g && g >= b, isTrue, reason: '浅色 textMuted 必须零蓝色');
  });

  test('文本与问事类排盘表单接入 DraftStore 草稿保存', () {
    final src = File('lib/pages/shushu_workbench_page.dart').readAsStringSync();
    expect(src.contains('DraftStore.load'), isTrue);
    expect(src.contains('DraftStore.save'), isTrue);
    expect(src.contains('DraftStore.clear'), isTrue);
    expect(src.contains('ShushuInput.text'), isTrue);
    expect(src.contains("_texts['question']"), isTrue);
  });

  testWidgets('MjEmptyState 正常渲染标题、白话说明与胶囊行动按钮', (tester) async {
    MjColors.apply(MjThemeStyle.ink);
    addTearDown(() => MjColors.apply(MjThemeStyle.ink));
    await tester.pumpWidget(
      MaterialApp(
        theme: MjTheme.build(MjThemeStyle.ink),
        home: Scaffold(
          body: MjEmptyState(
            title: '没有找到相关内容',
            message: '可以换个词，或清空筛选再看看。',
            actionLabel: '清空筛选',
            onAction: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('没有找到相关内容'), findsOneWidget);
    expect(find.text('可以换个词，或清空筛选再看看。'), findsOneWidget);
    expect(find.text('清空筛选'), findsOneWidget);
    expect(find.byType(MjPillButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
