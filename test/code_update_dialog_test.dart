import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/update/app_updater.dart';
import 'package:mojing_app/update/code_update_dialog.dart';

void main() {
  test('UpdateManifest parses versionCode and apkUrl', () {
    final m = UpdateManifest.tryParse({
      'codeVersion': '2.2.4',
      'versionCode': 2000024,
      'resourceVersion': '2026.12.18.6',
      'apkUrl': 'https://example.test/files/mojing.apk',
      'notes': '测试更新说明',
    });
    expect(m, isNotNull);
    expect(m!.codeVersion, '2.2.4');
    expect(m.versionCode, 2000024);
    expect(m.apkUrl, 'https://example.test/files/mojing.apk');
    expect(m.notes, '测试更新说明');
  });

  testWidgets(
    'CodeUpdateDialog shows version, notes and browser download action',
    (tester) async {
      MjColors.apply(MjThemeStyle.ink);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CodeUpdateDialog(
              manifest: const UpdateManifest(
                resourceVersion: '2026.12.18.6',
                codeVersion: '2.2.4',
                versionCode: 2000024,
                apkUrl: 'https://example.test/files/mojing.apk',
                notes: '启动时自动检查新版本，发现更新会弹窗提示',
              ),
              currentVersion: '2.2.3',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.text('v2.2.4'), findsOneWidget);
      expect(find.text('当前 v2.2.3'), findsOneWidget);
      expect(find.textContaining('启动时自动检查新版本'), findsOneWidget);
      expect(find.text('立即更新'), findsOneWidget);
      expect(find.text('用浏览器下载'), findsOneWidget);
      expect(find.text('稍后'), findsOneWidget);
      expect(find.textContaining('应用内下载'), findsOneWidget);
    },
  );
}
