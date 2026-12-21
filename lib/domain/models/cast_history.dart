/// 起课历史 & 回收站条目：领域模型（纯 Dart，不依赖 UI / 存储 / 网络）。
///
/// 放在 domain 层后，`remote/history_api.dart` 只依赖这里，
/// 不再反向依赖 `state/stores.dart`；`stores.dart` 仍 re-export，旧 import 全部兼容。
library;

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
