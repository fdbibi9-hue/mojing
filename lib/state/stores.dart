/// 草稿与历史记录的本地存储。
///
/// 草稿：表单填到一半划走，回来还在；提交成功后清掉。
/// 历史：每次起课记一条（方法 + 标题 + 主结论 + 输入），可回看并一键复现。
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class DraftStore {
  static const String _prefix = 'mj.draft.';

  static Future<void> save(String key, Map<String, dynamic> data) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('$_prefix$key', jsonEncode(data));
  }

  static Future<Map<String, dynamic>> load(String key) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('$_prefix$key');
    if (raw == null || raw.isEmpty) return const {};
    try {
      final j = jsonDecode(raw);
      return j is Map ? Map<String, dynamic>.from(j) : const {};
    } catch (_) {
      return const {};
    }
  }

  static Future<void> clear(String key) async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove('$_prefix$key');
  }
}

/// 一条起课历史
class CastHistoryEntry {
  const CastHistoryEntry({
    required this.method,
    required this.title,
    required this.headline,
    required this.input,
    required this.at,
  });

  final String method;
  final String title;
  final String headline;
  final Map<String, dynamic> input;
  final int at;

  Map<String, dynamic> toJson() => {
    'method': method,
    'title': title,
    'headline': headline,
    'input': input,
    'at': at,
  };

  static CastHistoryEntry? tryParse(dynamic json) {
    if (json is! Map) return null;
    final m = Map<String, dynamic>.from(json);
    final method = '${m['method'] ?? ''}';
    if (method.isEmpty) return null;
    final input = m['input'] is Map
        ? Map<String, dynamic>.from(m['input'] as Map)
        : <String, dynamic>{};
    return CastHistoryEntry(
      method: method,
      title: '${m['title'] ?? ''}',
      headline: '${m['headline'] ?? ''}',
      input: input,
      at: (m['at'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 回收站里的一条起课记录。
class CastTrashEntry {
  const CastTrashEntry({required this.entry, required this.deletedAt});

  final CastHistoryEntry entry;

  /// 删除时间（毫秒时间戳）
  final int deletedAt;

  Map<String, dynamic> toJson() => {'deletedAt': deletedAt, ...entry.toJson()};

  static CastTrashEntry? tryParse(dynamic json) {
    if (json is! Map) return null;
    final e = CastHistoryEntry.tryParse(json);
    if (e == null) return null;
    return CastTrashEntry(
      entry: e,
      deletedAt: (json['deletedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class HistoryStore {
  static const String _key = 'mj.castHistory';
  static const String _trashKey = 'mj.castHistoryTrash';
  static const int _max = 50;
  static const int maxTrash = 200;

  /// 历史跟着账号走：登录用户按 userId 分桶，未登录落 guest
  static String _keyOf(String scope) => '$_key.$scope';
  static String _trashKeyOf(String scope) => '$_trashKey.$scope';

  static String entryKey(CastHistoryEntry e) => '${e.method}|${e.at}';

  static Future<List<CastHistoryEntry>> load({String scope = 'guest'}) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_keyOf(scope));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (CastHistoryEntry.tryParse(e) case final x?) x,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> add(
    CastHistoryEntry entry, {
    String scope = 'guest',
  }) async {
    final all = await load(scope: scope);
    final next = [entry, ...all].take(_max).toList();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyOf(scope),
      jsonEncode([for (final e in next) e.toJson()]),
    );
  }

  /// 把云端历史并进本机：按 method + at 去重，时间倒序，最多 50 条。
  static Future<void> merge(
    List<CastHistoryEntry> incoming, {
    String scope = 'guest',
  }) async {
    if (incoming.isEmpty) return;
    final local = await load(scope: scope);
    final trashKeys = <String>{
      for (final t in await loadTrash(scope: scope)) entryKey(t.entry),
    };
    final seen = <String>{for (final e in local) entryKey(e)};
    final merged = <CastHistoryEntry>[...local];
    for (final e in incoming) {
      final k = entryKey(e);
      if (trashKeys.contains(k)) continue;
      if (seen.add(k)) merged.add(e);
    }
    merged.sort((a, b) => b.at.compareTo(a.at));
    final next = merged.take(_max).toList();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyOf(scope),
      jsonEncode([for (final e in next) e.toJson()]),
    );
  }

  /// 删除一条起课记录（method + at 唯一确定一条）。
  static Future<void> removeEntry(
    CastHistoryEntry entry, {
    String scope = 'guest',
  }) async {
    await removeEntries([entry], scope: scope);
  }

  /// 批量删除起课记录（默认移入回收站；toTrash=false 用于彻底删除）。
  static Future<void> removeEntries(
    Iterable<CastHistoryEntry> entries, {
    String scope = 'guest',
    bool toTrash = true,
  }) async {
    final keys = {for (final e in entries) entryKey(e)};
    if (keys.isEmpty) return;
    final list = await load(scope: scope);
    final removed = list.where((e) => keys.contains(entryKey(e))).toList();
    if (removed.isEmpty) return;
    if (toTrash) {
      final trash = await loadTrash(scope: scope);
      final now = DateTime.now().millisecondsSinceEpoch;
      final nextTrash = [
        for (final e in removed) CastTrashEntry(entry: e, deletedAt: now),
        ...trash.where((t) => !keys.contains(entryKey(t.entry))),
      ];
      await _saveTrash(nextTrash.take(maxTrash).toList(), scope: scope);
    }
    final next = list.where((e) => !keys.contains(entryKey(e))).toList();
    await _save(next, scope: scope);
  }

  /// 读取回收站（按删除时间倒序，最多保留 [maxTrash] 条）。
  static Future<List<CastTrashEntry>> loadTrash({
    String scope = 'guest',
  }) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_trashKeyOf(scope));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (CastTrashEntry.tryParse(e) case final t?) t,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _save(
    List<CastHistoryEntry> list, {
    String scope = 'guest',
  }) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyOf(scope),
      jsonEncode([for (final e in list) e.toJson()]),
    );
  }

  static Future<void> _saveTrash(
    List<CastTrashEntry> list, {
    String scope = 'guest',
  }) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _trashKeyOf(scope),
      jsonEncode([for (final e in list) e.toJson()]),
    );
  }

  /// 从回收站恢复起课记录（按 at 时间倒序并回历史列表）。
  static Future<void> restoreTrash(
    Iterable<CastTrashEntry> entries, {
    String scope = 'guest',
  }) async {
    final keys = {for (final e in entries) entryKey(e.entry)};
    if (keys.isEmpty) return;
    final trash = await loadTrash(scope: scope);
    final picked = trash
        .where((t) => keys.contains(entryKey(t.entry)))
        .toList();
    if (picked.isEmpty) return;
    final active = await load(scope: scope);
    final merged = <CastHistoryEntry>[
      for (final t in picked) t.entry,
      ...active.where((e) => !keys.contains(entryKey(e))),
    ]..sort((a, b) => b.at.compareTo(a.at));
    await _save(merged.take(_max).toList(), scope: scope);
    await _saveTrash(
      trash.where((t) => !keys.contains(entryKey(t.entry))).toList(),
      scope: scope,
    );
  }

  /// 彻底删除回收站中的记录（不可恢复）。
  static Future<void> purgeTrash(
    Iterable<CastTrashEntry> entries, {
    String scope = 'guest',
  }) async {
    final keys = {for (final e in entries) entryKey(e.entry)};
    if (keys.isEmpty) return;
    final trash = await loadTrash(scope: scope);
    await _saveTrash(
      trash.where((t) => !keys.contains(entryKey(t.entry))).toList(),
      scope: scope,
    );
  }

  /// 清空回收站。
  static Future<void> emptyTrash({String scope = 'guest'}) async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_trashKeyOf(scope));
  }

  static Future<void> clear({String scope = 'guest'}) async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_keyOf(scope));
  }
}

/// 一条 AI 解读历史（本地保存，按账号分桶）。
class AiHistoryEntry {
  const AiHistoryEntry({
    required this.id,
    required this.method,
    required this.title,
    required this.mode,
    required this.text,
    required this.at,
    this.model,
  });

  final String id;

  /// 来源：ziwei / bazi / vedic / heming / buqua / shushu:<id>
  final String method;
  final String title;

  /// local / quick / full
  final String mode;
  final String text;

  /// 毫秒时间戳
  final int at;

  /// 用的模型（可选）
  final String? model;

  String get snippet {
    final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length <= 64 ? t : '${t.substring(0, 64)}…';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'method': method,
    'title': title,
    'mode': mode,
    'text': text,
    'at': at,
    if (model != null) 'model': model,
  };

  static AiHistoryEntry? tryParse(dynamic json) {
    if (json is! Map) return null;
    final m = Map<String, dynamic>.from(json);
    final id = '${m['id'] ?? ''}';
    final text = '${m['text'] ?? ''}';
    if (id.isEmpty || text.isEmpty) return null;
    return AiHistoryEntry(
      id: id,
      method: '${m['method'] ?? ''}',
      title: '${m['title'] ?? ''}',
      mode: '${m['mode'] ?? 'quick'}',
      text: text,
      at: (m['at'] as num?)?.toInt() ?? 0,
      model: m['model']?.toString(),
    );
  }
}

/// AI 解读历史的本地仓库：跟起课历史同一个分桶口径（登录按 userId，未登录 guest）。
class AiHistoryStore {
  static const String _key = 'mj.aiHistory';
  static const int max = 30;
  static const int _maxText = 12000;

  static String _keyOf(String scope) => '$_key.$scope';

  static Future<List<AiHistoryEntry>> load({String scope = 'guest'}) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_keyOf(scope));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (AiHistoryEntry.tryParse(e) case final x?) x,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<AiHistoryEntry?> add({
    required String method,
    required String title,
    required String mode,
    required String text,
    String? model,
    String scope = 'guest',
  }) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    final at = DateTime.now().millisecondsSinceEpoch;
    final e = AiHistoryEntry(
      id: '$at-${method.hashCode.toRadixString(36)}',
      method: method,
      title: title,
      mode: mode,
      text: t.length > _maxText ? t.substring(0, _maxText) : t,
      at: at,
      model: model,
    );
    final all = await load(scope: scope);
    final next = [e, ...all].take(max).toList();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyOf(scope),
      jsonEncode([for (final x in next) x.toJson()]),
    );
    return e;
  }

  static Future<void> remove(String id, {String scope = 'guest'}) async {
    final all = await load(scope: scope);
    final next = all.where((e) => e.id != id).toList();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyOf(scope),
      jsonEncode([for (final x in next) x.toJson()]),
    );
  }

  static Future<void> clear({String scope = 'guest'}) async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_keyOf(scope));
  }
}
