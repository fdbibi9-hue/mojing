import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart';

class _FakeRust implements RustCore {
  String? activeVersion = '2026.12.18.1';

  @override
  String get libraryVersion => 'fake';
  @override
  Future<ActiveState> activeInfo(String root) async => ActiveState(
        activeVersion,
        activeVersion == null ? 0 : 5,
        activeVersion == null ? 0 : 37445,
        activeVersion == null
            ? const []
            : [BackupEntry('2026.12.17.1__1', '2026.12.17.1', 1797552000000)],
        false,
      );
  @override
  Future<void> checkDiskSpace(String path, int requiredBytes) async {}
  @override
  Future<CleanOutcome> clean(String root, {required int keepBackups, String? tmpDir, int tmpMaxAgeSecs = 0}) async =>
      CleanOutcome(const [], 0, 0);
  @override
  Future<SwitchOutcome> commitSwitch(String root, int maxBackups) async => SwitchOutcome(null, null, null, const []);
  @override
  Future<int> diskAvailable(String path) async => 1 << 30;
  @override
  Future<RecoverOutcome> recover(String root) async => RecoverOutcome('none', '2026.12.18.1');
  @override
  Future<void> resetToBuiltin(String root) async => activeVersion = null;
  @override
  Future<SwitchOutcome> rollback(String root) async {
    final previous = activeVersion;
    activeVersion = '2026.12.17.1';
    return SwitchOutcome(previous, activeVersion, activeVersion, const []);
  }
  @override
  Future<String> sha256File(String path) async => 'a' * 64;
  @override
  Future<String> sha256Text(String text) async => 'a' * 64;
  @override
  Future<DirInfo> stageDiff(String root, String diffZipPath, {int maxTotalBytes = 0}) async => DirInfo('x', 0, 0);
  @override
  Future<DirInfo> stageFull(String root, String zipPath, {int maxTotalBytes = 0}) async => DirInfo('x', 0, 0);
  @override
  Future<DirInfo> verifyDir(String dir) async => DirInfo('x', 0, 0);
  @override
  Future<void> verifyFile(String path, String sha256, int expectedSize) async {}
}

class _RecordingReporter implements UpdateReporter {
  final List<UpdateReport> reports = [];
  @override
  void report(UpdateReport r, {required String deviceId, required String appVersion, required String platform}) =>
      reports.add(r);
}

void main() {
  late Directory tmp;
  late UpdateController controller;
  late _FakeRust rust;
  late _RecordingReporter reporter;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('mj_ui_');
    final store = UpdateStore(MemoryKeyValueStore());
    await store.addHistory(HistoryEntry(time: 1797552000000, from: null, to: '2026.12.18.1', result: 'success'));
    await store.addHistory(HistoryEntry(time: 1797552100000, from: '2026.12.18.1', to: '2026.12.19.1', result: 'failed'));
    rust = _FakeRust();
    reporter = _RecordingReporter();
    final manager = UpdateManager(
      config: UpdateConfig(
        manifestUrl: Uri.parse('https://example.com/manifest.json'),
        appVersion: '1.7.11',
        builtInResourceVersion: '0',
        platform: 'test',
      ),
      rust: rust,
      reporter: reporter,
      store: store,
      paths: UpdatePaths(tmp),
      log: UpdateLogger(Directory('${tmp.path}/logs')),
    );
    controller = UpdateController(manager, builtInVersion: '0');
  });

  tearDown(() {
    controller.dispose();
    tmp.deleteSync(recursive: true);
  });

  for (final size in const [Size(320, 640), Size(411, 891)]) {
    testWidgets('resource version page renders without overflow at $size', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: ResourceVersionPage(controller: controller)));
      await tester.pumpAndSettle();
      expect(find.text('2026.12.18.1'), findsWidgets);
      expect(find.text('更新成功'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('自动静默更新'), findsOneWidget);
      await tester.tap(find.text('允许使用移动网络'));
      await tester.pumpAndSettle();
      expect(controller.settings.allowCellular, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('resource version page refreshes after rollback / reset', (tester) async {
    tester.view.physicalSize = const Size(411, 891) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ResourceVersionPage(controller: controller)));
    await tester.pumpAndSettle();
    expect(find.text('2026.12.18.1'), findsWidgets);

    await tester.ensureVisible(find.text('回滚上一版'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回滚上一版'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(rust.activeVersion, '2026.12.17.1');
    expect(find.text('2026.12.17.1'), findsWidgets);
    expect(find.text('2026.12.18.1'), findsNothing);

    await tester.ensureVisible(find.text('恢复内置资源'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复内置资源'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    // Reset runs through several async layers; keep pumping frames so the
    // controller notification and the following info refresh both land.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(rust.activeVersion, isNull);
    expect(find.text('2026.12.17.1'), findsNothing);
    expect(controller.effectiveVersion, '0');

    await tester.pump();
    expect(
      reporter.reports.where((r) => r.event == 'reset'),
      isNotEmpty,
      reason: 'manual reset should emit a reset report event',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('progress view renders all phases', (tester) async {
    for (final p in UpdatePhase.values) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UpdateProgressView(
            snapshot: UpdateSnapshot(
              phase: p,
              received: 512,
              total: 2048,
              speed: 1024,
              error: p == UpdatePhase.failed ? const UpdateError(UpdateErrorKind.diskSpace, 'x') : null,
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull, reason: p.name);
    }
  });
}
