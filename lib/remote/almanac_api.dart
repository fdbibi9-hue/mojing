/// 每日黄历远程服务：拉取 `/api/almanac/today`，按北京日期落盘缓存。
///
/// 打开时若当天未同步、或距上次同步超过 2 小时，自动拉服务器最新数据。
/// 无网络时由调用方提供的本地历法生成可用黄历（标注离线推演）。
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/almanac.dart';
import 'api_client.dart';

typedef AlmanacLocalBuilder = AlmanacDay Function(DateTime date);

/// 一次加载结果。
class AlmanacLoad {
  const AlmanacLoad({
    required this.day,
    required this.fromCache,
    required this.offline,
    this.syncedAt,
  });

  final AlmanacDay day;
  final bool fromCache;
  final bool offline;
  final DateTime? syncedAt;
}

class AlmanacApi {
  AlmanacApi({this.localBuilder});

  /// 无网络时的本地历法。页面应传入基于 [defaultLunarBridge] 的实现。
  final AlmanacLocalBuilder? localBuilder;

  static const Duration staleAfter = Duration(hours: 2);

  static String cacheKey(String ymd) => 'mj.almanac.$ymd';

  /// 读取指定日（默认北京今日）。[force] 为 true 时跳过新鲜缓存。
  Future<AlmanacLoad> load({
    DateTime? date,
    bool force = false,
  }) async {
    final target = date ?? beijingNow();
    final ymd = formatYmd(DateTime(target.year, target.month, target.day));
    final cached = await _readCache(ymd);
    final now = DateTime.now().toUtc();

    final cacheFresh = cached != null &&
        !cached.offline &&
        cached.syncedAt != null &&
        now.difference(cached.syncedAt!) < staleAfter;

    if (!force && cacheFresh) {
      return AlmanacLoad(
        day: cached.day,
        fromCache: true,
        offline: false,
        syncedAt: cached.syncedAt,
      );
    }

    try {
      final remote = await fetch(ymd);
      await _writeCache(ymd, remote, offline: false);
      return AlmanacLoad(
        day: remote,
        fromCache: false,
        offline: false,
        syncedAt: DateTime.now().toUtc(),
      );
    } catch (_) {
      if (cached != null) {
        return AlmanacLoad(
          day: cached.day,
          fromCache: true,
          offline: cached.offline,
          syncedAt: cached.syncedAt,
        );
      }
      final local = _offline(DateTime(target.year, target.month, target.day));
      await _writeCache(ymd, local, offline: true);
      return AlmanacLoad(day: local, fromCache: false, offline: true);
    }
  }

  /// 仅请求服务器，不读缓存。
  Future<AlmanacDay> fetch(String ymd) async {
    final today = beijingYmd();
    final query = ymd == today ? null : {'date': ymd};
    final raw = await MjHttp.instance.getJson(
      '/api/almanac/today',
      query: query,
      timeout: const Duration(seconds: 12),
    );
    if (raw is! Map) {
      throw MjApiException(500, '/api/almanac/today', 'invalid json');
    }
    final map = Map<String, dynamic>.from(raw);
    final payload = map['data'] is Map
        ? Map<String, dynamic>.from(map['data'] as Map)
        : map;
    return AlmanacDay.fromJson(payload);
  }

  /// 未来 [days] 天（含起始日）：优先缓存/网络，失败则本地推演。
  Future<List<AlmanacDay>> loadRange({
    DateTime? start,
    int days = 30,
  }) async {
    final origin = start ?? beijingNow();
    final base = DateTime(origin.year, origin.month, origin.day);
    final out = <AlmanacDay>[];
    for (var i = 0; i < days; i++) {
      final d = DateTime(base.year, base.month, base.day + i);
      final loaded = await load(date: d);
      out.add(loaded.day);
    }
    return out;
  }

  /// 按事项筛选未来吉日。
  Future<List<AlmanacDay>> luckyDays({
    required String activity,
    DateTime? start,
    int days = 30,
  }) async {
    final range = await loadRange(start: start, days: days);
    return filterLuckyDays(range, activity);
  }

  AlmanacDay _offline(DateTime date) {
    final builder = localBuilder;
    if (builder != null) return builder(date);
    throw StateError('离线推演未接入本地历法');
  }

  Future<_CacheEntry?> _readCache(String ymd) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(cacheKey(ymd));
      if (raw == null || raw.isEmpty) return null;
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final map = Map<String, dynamic>.from(j);
      final dayJson = map['day'] is Map
          ? Map<String, dynamic>.from(map['day'] as Map)
          : map;
      final synced = DateTime.tryParse('${map['syncedAt'] ?? ''}');
      final offline = map['offline'] == true || dayJson['offline'] == true;
      return _CacheEntry(
        day: AlmanacDay.fromJson(dayJson, offline: offline),
        syncedAt: synced,
        offline: offline,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(
    String ymd,
    AlmanacDay day, {
    required bool offline,
  }) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        cacheKey(ymd),
        jsonEncode({
          'syncedAt': DateTime.now().toUtc().toIso8601String(),
          'offline': offline,
          'day': day.copyWith(offline: offline).toJson(),
        }),
      );
    } catch (_) {}
  }
}

class _CacheEntry {
  const _CacheEntry({
    required this.day,
    required this.syncedAt,
    required this.offline,
  });

  final AlmanacDay day;
  final DateTime? syncedAt;
  final bool offline;
}
