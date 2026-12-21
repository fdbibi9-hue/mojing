/// 排盘历史云端同步（换设备登录同一账号也能看到）。
///
/// 服务器：`GET/POST /api/cast-history`（按 x-auth-token 认人，存 data/cast-history/<userId>.json）。
library;

import '../domain/models/cast_history.dart';
import 'api_client.dart';

class HistoryApi {
  const HistoryApi();

  static const String path = '/api/cast-history';

  /// 拉取当前账号的云端历史（最新在前）
  Future<List<CastHistoryEntry>> fetch(String token) async {
    final json = await MjHttp.instance.getJson(path, token: token);
    final items = json is Map ? json['items'] : null;
    if (items is! List) return const [];
    return [
      for (final e in items)
        if (CastHistoryEntry.tryParse(e) case final x?) x,
    ];
  }

  /// 上传一条（服务器按 method + at 去重，最多留 50 条）
  Future<void> add(String token, CastHistoryEntry entry) async {
    await MjHttp.instance.postJson(
      path,
      body: {'entry': entry.toJson()},
      token: token,
    );
  }
}
