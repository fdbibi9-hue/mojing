import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

/// Bridges the Dart [UpdateManager] to Flutter widgets. Pure delegation: no
/// business logic and no IO beyond what the manager exposes.
class UpdateController extends ChangeNotifier {
  final UpdateManager manager;
  final String builtInVersion;
  late final StreamSubscription<UpdateSnapshot> _sub;

  UpdateSnapshot _snapshot;
  UpdateDecision? _decision;

  UpdateController(this.manager, {required this.builtInVersion}) : _snapshot = manager.snapshot {
    _sub = manager.stream.listen((s) {
      _snapshot = s;
      notifyListeners();
    });
  }

  UpdateSnapshot get snapshot => _snapshot;
  UpdateDecision? get decision => _decision;
  UpdatePlan? get pendingPlan => _decision?.plan;
  UpdateSettings get settings => manager.settings;
  List<HistoryEntry> get history => manager.store.history;
  String get effectiveVersion => _snapshot.activeVersion ?? manager.store.activeVersion ?? builtInVersion;

  Future<UpdateDecision?> check({bool manual = true}) async {
    _decision = await manager.check(manual: manual);
    notifyListeners();
    return _decision;
  }

  Future<UpdateDecision?> silentCheck() async {
    _decision = await manager.silentLaunchCheck();
    notifyListeners();
    return _decision;
  }

  /// True when starting [plan] now would use mobile data without consent.
  Future<bool> needsCellularConsent() async =>
      !settings.allowCellular && await manager.network.current() == NetworkType.cellular;

  Future<bool> start({bool userConfirmedCellular = false}) async {
    final plan = pendingPlan;
    if (plan == null) return false;
    final ok = await manager.apply(plan, userConfirmedCellular: userConfirmedCellular);
    if (ok) _decision = null;
    notifyListeners();
    return ok;
  }

  void cancel() => manager.cancel();

  Future<void> saveSettings(UpdateSettings s) async {
    await manager.saveSettings(s);
    notifyListeners();
  }

  Future<ActiveState?> info() async {
    try {
      return await manager.info();
    } catch (_) {
      return null;
    }
  }

  Future<String?> rollback() async {
    final v = await manager.rollback();
    notifyListeners();
    return v;
  }

  Future<void> resetToBuiltin() async {
    await manager.resetToBuiltin();
    notifyListeners();
  }

  Future<File> exportLogs() =>
      manager.exportLogs(File('${manager.paths.base.path}${Platform.pathSeparator}mojing-update-logs.txt'));

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
