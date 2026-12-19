import 'dart:convert';
import 'dart:math';

import 'kv_store.dart';

/// Stage of a persisted, resumable task.
enum TaskStage { downloading, downloaded, committing }

/// Persisted update task, survives the app being killed.
class UpdateTask {
  final String targetVersion;
  final String kind; // full | patch
  final String? fromVersion;
  final String url;
  final String sha256;
  final int size;
  final int unpackedSize;
  final String fileName;
  final TaskStage stage;
  final int attempts;
  final int createdAt;

  UpdateTask({
    required this.targetVersion,
    required this.kind,
    this.fromVersion,
    required this.url,
    required this.sha256,
    required this.size,
    required this.unpackedSize,
    required this.fileName,
    required this.stage,
    this.attempts = 0,
    required this.createdAt,
  });

  UpdateTask copyWith({TaskStage? stage, int? attempts}) => UpdateTask(
        targetVersion: targetVersion,
        kind: kind,
        fromVersion: fromVersion,
        url: url,
        sha256: sha256,
        size: size,
        unpackedSize: unpackedSize,
        fileName: fileName,
        stage: stage ?? this.stage,
        attempts: attempts ?? this.attempts,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'targetVersion': targetVersion,
        'kind': kind,
        'fromVersion': fromVersion,
        'url': url,
        'sha256': sha256,
        'size': size,
        'unpackedSize': unpackedSize,
        'fileName': fileName,
        'stage': stage.name,
        'attempts': attempts,
        'createdAt': createdAt,
      };

  static UpdateTask? tryParse(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return UpdateTask(
        targetVersion: j['targetVersion'] as String,
        kind: j['kind'] as String,
        fromVersion: j['fromVersion'] as String?,
        url: j['url'] as String,
        sha256: j['sha256'] as String,
        size: (j['size'] as num).toInt(),
        unpackedSize: (j['unpackedSize'] as num? ?? 0).toInt(),
        fileName: j['fileName'] as String,
        stage: TaskStage.values.byName(j['stage'] as String),
        attempts: (j['attempts'] as num? ?? 0).toInt(),
        createdAt: (j['createdAt'] as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

class HistoryEntry {
  final int time;
  final String? from;
  final String? to;
  final String result; // success | failed | rollback | reset
  final String? detail;

  HistoryEntry({required this.time, this.from, this.to, required this.result, this.detail});

  Map<String, dynamic> toJson() => {'time': time, 'from': from, 'to': to, 'result': result, 'detail': detail};

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        time: (j['time'] as num).toInt(),
        from: j['from'] as String?,
        to: j['to'] as String?,
        result: j['result'] as String,
        detail: j['detail'] as String?,
      );
}

class UpdateSettings {
  /// Allow downloads on metered (cellular) networks without asking.
  final bool allowCellular;

  /// Check & apply updates silently in the background (Wi-Fi only unless [allowCellular]).
  final bool silentAuto;

  /// Ask the user to restart after a successful update.
  final bool promptRestart;

  const UpdateSettings({this.allowCellular = false, this.silentAuto = true, this.promptRestart = true});

  UpdateSettings copyWith({bool? allowCellular, bool? silentAuto, bool? promptRestart}) => UpdateSettings(
        allowCellular: allowCellular ?? this.allowCellular,
        silentAuto: silentAuto ?? this.silentAuto,
        promptRestart: promptRestart ?? this.promptRestart,
      );
}

/// All persisted hot-update state (keys prefixed `mj.hu.`).
class UpdateStore {
  static const _kActive = 'mj.hu.activeVersion';
  static const _kTask = 'mj.hu.task';
  static const _kHistory = 'mj.hu.history';
  static const _kDevice = 'mj.hu.deviceId';
  static const _kCellular = 'mj.hu.allowCellular';
  static const _kSilent = 'mj.hu.silentAuto';
  static const _kRestart = 'mj.hu.promptRestart';
  static const _kBoot = 'mj.hu.pendingBoots';
  static const _kLastCheck = 'mj.hu.lastCheckAt';
  static const int maxHistory = 30;

  final KeyValueStore kv;
  UpdateStore(this.kv);

  String? get activeVersion => kv.getString(_kActive);
  Future<void> setActiveVersion(String? v) => v == null ? kv.remove(_kActive) : kv.setString(_kActive, v);

  UpdateTask? get task => UpdateTask.tryParse(kv.getString(_kTask));
  Future<void> saveTask(UpdateTask t) => kv.setString(_kTask, jsonEncode(t.toJson()));
  Future<void> clearTask() => kv.remove(_kTask);

  List<HistoryEntry> get history {
    final s = kv.getString(_kHistory);
    if (s == null) return [];
    try {
      return (jsonDecode(s) as List<dynamic>)
          .map((e) => HistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addHistory(HistoryEntry e) {
    final list = [e, ...history].take(maxHistory).map((h) => h.toJson()).toList();
    return kv.setString(_kHistory, jsonEncode(list));
  }

  /// Random, non-personal install id used only for rollout bucketing.
  Future<String> deviceId() async {
    final existing = kv.getString(_kDevice);
    if (existing != null && existing.isNotEmpty) return existing;
    final r = Random.secure();
    final id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    await kv.setString(_kDevice, id);
    return id;
  }

  UpdateSettings get settings => UpdateSettings(
        allowCellular: kv.getBool(_kCellular) ?? false,
        silentAuto: kv.getBool(_kSilent) ?? true,
        promptRestart: kv.getBool(_kRestart) ?? true,
      );

  Future<void> saveSettings(UpdateSettings s) async {
    await kv.setBool(_kCellular, s.allowCellular);
    await kv.setBool(_kSilent, s.silentAuto);
    await kv.setBool(_kRestart, s.promptRestart);
  }

  /// Crash guard counter: incremented at boot, reset once the app is healthy.
  int get pendingBoots => kv.getInt(_kBoot) ?? 0;
  Future<void> setPendingBoots(int n) => kv.setInt(_kBoot, n);

  int get lastCheckAt => kv.getInt(_kLastCheck) ?? 0;
  Future<void> setLastCheckAt(int ms) => kv.setInt(_kLastCheck, ms);
}
