/// 草稿与历史记录的本地存储。
///
/// 草稿：表单填到一半划走，回来还在；提交成功后清掉。
/// 历史：每次起课记一条（方法 + 标题 + 主结论 + 输入），可回看并一键复现。
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/cast_history.dart';

export '../domain/models/cast_history.dart';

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

  /// 按 method + at 覆盖写回一条起课记录（用于置顶、改标签）。
  static Future<void> updateEntry(
    CastHistoryEntry entry, {
    String scope = 'guest',
  }) async {
    final all = await load(scope: scope);
    final key = entryKey(entry);
    var found = false;
    final next = <CastHistoryEntry>[];
    for (final e in all) {
      if (entryKey(e) == key) {
        found = true;
        next.add(entry);
      } else {
        next.add(e);
      }
    }
    if (!found) return;
    await _save(next, scope: scope);
  }

  /// 切换起课记录的置顶收藏。
  static Future<void> togglePin(
    CastHistoryEntry entry, {
    String scope = 'guest',
  }) async {
    final all = await load(scope: scope);
    final key = entryKey(entry);
    for (final e in all) {
      if (entryKey(e) == key) {
        await updateEntry(e.copyWith(pinned: !e.pinned), scope: scope);
        return;
      }
    }
  }

  /// 更新起课记录的自定义分组标签。
  static Future<void> setTag(
    CastHistoryEntry entry,
    String tag, {
    String scope = 'guest',
  }) async {
    final all = await load(scope: scope);
    final key = entryKey(entry);
    for (final e in all) {
      if (entryKey(e) == key) {
        await updateEntry(e.copyWith(tag: tag.trim()), scope: scope);
        return;
      }
    }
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
    this.person,
    this.pinned = false,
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

  /// 命盘所属人（姓名 / 合盘双方），用于历史记录按人分组
  final String? person;

  /// 收藏星标。旧 JSON 没有该字段时视为 false。
  final bool pinned;

  AiHistoryEntry copyWith({
    String? id,
    String? method,
    String? title,
    String? mode,
    String? text,
    int? at,
    String? model,
    String? person,
    bool? pinned,
  }) => AiHistoryEntry(
    id: id ?? this.id,
    method: method ?? this.method,
    title: title ?? this.title,
    mode: mode ?? this.mode,
    text: text ?? this.text,
    at: at ?? this.at,
    model: model ?? this.model,
    person: person ?? this.person,
    pinned: pinned ?? this.pinned,
  );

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
    if (person != null && person!.trim().isNotEmpty) 'person': person,
    if (pinned) 'pinned': true,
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
      person: m['person']?.toString(),
      pinned: m['pinned'] == true,
    );
  }
}

/// AI 解读历史的本地仓库：跟起课历史同一个分桶口径（登录按 userId，未登录 guest）。
class AiHistoryStore {
  static const String _key = 'mj.aiHistory';
  static const int max = 100;
  static const int _maxText = 12000;

  static String _keyOf(String scope) => '$_key.$scope';

  static Future<List<AiHistoryEntry>> load({String scope = 'guest'}) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_keyOf(scope));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      final parsed = <AiHistoryEntry>[];
      for (final e in list) {
        final x = AiHistoryEntry.tryParse(e);
        // 本地解读已下线：旧版本留下的 mode=local 记录直接剔除并回写清理。
        if (x == null || x.mode == 'local') continue;
        parsed.add(x);
      }
      if (parsed.length != list.length) {
        await sp.setString(_keyOf(scope), jsonEncode([for (final x in parsed) x.toJson()]));
      }
      return parsed;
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
    String? person,
    String scope = 'guest',
  }) async {
    if (mode == 'local') return null;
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
      person: (person ?? '').trim().isEmpty ? null : person!.trim(),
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

  /// 切换一条解读历史的收藏星标。
  static Future<void> togglePin(String id, {String scope = 'guest'}) async {
    final all = await load(scope: scope);
    var found = false;
    final next = <AiHistoryEntry>[];
    for (final e in all) {
      if (e.id == id) {
        found = true;
        next.add(e.copyWith(pinned: !e.pinned));
      } else {
        next.add(e);
      }
    }
    if (!found) return;
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyOf(scope),
      jsonEncode([for (final x in next) x.toJson()]),
    );
  }
}

/// 术数目录「常用收藏」：只存本机，按收藏先后排列。
class CatalogFavStore {
  static const String _key = 'mj.catalogFavs';

  static Future<List<String>> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      return sp.getStringList(_key) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<List<String>> toggle(String id) async {
    final cur = [...await load()];
    if (!cur.remove(id)) cur.add(id);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList(_key, cur);
    } catch (_) {
      // 测试或异常环境写不进去时仍返回内存结果，页面可继续展示
    }
    return cur;
  }
}

/// 知识库最近阅读的一条。
class KnowledgeRecentEntry {
  const KnowledgeRecentEntry({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle = '',
  });

  /// system:<id> / dataset:<id> / book:<slug> / topic:<star>|<topicKey>
  final String id;
  final String kind;
  final String title;
  final String subtitle;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
  };

  static KnowledgeRecentEntry? tryParse(dynamic json) {
    if (json is! Map) return null;
    final id = '${json['id'] ?? ''}';
    final title = '${json['title'] ?? ''}';
    if (id.isEmpty || title.isEmpty) return null;
    return KnowledgeRecentEntry(
      id: id,
      kind: '${json['kind'] ?? ''}',
      title: title,
      subtitle: '${json['subtitle'] ?? ''}',
    );
  }
}

/// 知识库最近阅读：最多保留 8 条，新的在前。
class KnowledgeRecentStore {
  static const String _key = 'mj.knowledgeRecent';
  static const int max = 8;

  static Future<List<KnowledgeRecentEntry>> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (KnowledgeRecentEntry.tryParse(e) case final x?) x,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<List<KnowledgeRecentEntry>> record(
    KnowledgeRecentEntry entry,
  ) async {
    final cur = await load();
    final next = [
      entry,
      ...cur.where((e) => e.id != entry.id),
    ].take(max).toList();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, jsonEncode([for (final e in next) e.toJson()]));
    } catch (_) {
      // 写失败不影响本次阅读
    }
    return next;
  }
}
