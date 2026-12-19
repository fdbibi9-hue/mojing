import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:test/test.dart';

void main() {
  test('happy path transitions', () {
    final seen = <UpdatePhase>[];
    final sm = UpdateStateMachine(onChange: (s) => seen.add(s.phase));
    for (final p in [
      UpdatePhase.checking,
      UpdatePhase.available,
      UpdatePhase.downloading,
      UpdatePhase.downloading, // progress update
      UpdatePhase.verifying,
      UpdatePhase.extracting,
      UpdatePhase.switching,
      UpdatePhase.success,
      UpdatePhase.idle,
    ]) {
      sm.emit(UpdateSnapshot(phase: p));
    }
    expect(seen.last, UpdatePhase.idle);
    expect(seen.length, 9);
  });

  test('patch path and fallback to download', () {
    final sm = UpdateStateMachine();
    for (final p in [
      UpdatePhase.downloading,
      UpdatePhase.verifying,
      UpdatePhase.patching,
      UpdatePhase.downloading, // fallback to full package
      UpdatePhase.verifying,
      UpdatePhase.extracting,
      UpdatePhase.switching,
      UpdatePhase.failed,
      UpdatePhase.downloading, // retry
    ]) {
      sm.emit(UpdateSnapshot(phase: p));
    }
  });

  test('illegal transitions throw', () {
    final sm = UpdateStateMachine();
    expect(() => sm.emit(const UpdateSnapshot(phase: UpdatePhase.switching)), throwsA(isA<IllegalTransitionError>()));
    sm.emit(const UpdateSnapshot(phase: UpdatePhase.checking));
    expect(() => sm.emit(const UpdateSnapshot(phase: UpdatePhase.success)), throwsA(isA<IllegalTransitionError>()));
    expect(UpdateStateMachine.canTransition(UpdatePhase.extracting, UpdatePhase.idle), isFalse);
  });

  test('every phase can reach idle or failed', () {
    for (final p in UpdatePhase.values) {
      if (p == UpdatePhase.idle) continue;
      final ok = UpdateStateMachine.canTransition(p, UpdatePhase.idle) ||
          UpdateStateMachine.canTransition(p, UpdatePhase.failed);
      expect(ok, isTrue, reason: p.name);
    }
  });

  test('snapshot helpers', () {
    const s = UpdateSnapshot(phase: UpdatePhase.downloading, received: 50, total: 200);
    expect(s.progress, 0.25);
    expect(s.isBusy, isTrue);
    expect(s.copyWith(phase: UpdatePhase.success).isBusy, isFalse);
    const err = UpdateError(UpdateErrorKind.timeout, 't');
    expect(err.retryable, isTrue);
    expect(const UpdateError(UpdateErrorKind.zipCorrupt, 'z').retryable, isFalse);
  });

  test('store persists task, history, settings and device id', () async {
    final store = UpdateStore(MemoryKeyValueStore());
    expect(store.task, isNull);
    await store.saveTask(UpdateTask(
      targetVersion: '2026.12.18.1',
      kind: 'full',
      url: 'https://x/y.zip',
      sha256: 'a' * 64,
      size: 10,
      unpackedSize: 20,
      fileName: 'f.zip',
      stage: TaskStage.downloading,
      createdAt: 1,
    ));
    expect(store.task!.stage, TaskStage.downloading);
    for (var i = 0; i < 40; i++) {
      await store.addHistory(HistoryEntry(time: i, result: 'success', to: '$i'));
    }
    expect(store.history.length, UpdateStore.maxHistory);
    expect(store.history.first.to, '39');
    final id = await store.deviceId();
    expect(id.length, 32);
    expect(await store.deviceId(), id);
    await store.saveSettings(const UpdateSettings(allowCellular: true, silentAuto: false));
    expect(store.settings.allowCellular, isTrue);
    expect(store.settings.silentAuto, isFalse);
  });
}
