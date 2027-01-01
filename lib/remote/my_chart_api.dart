/// 「我的命盘」云端同步：客户端选中的命盘会保存到账号下，
/// QQ 机器人「墨墨」通过绑定关系读取它来查个人黄历与今日运势。
///
/// 服务器：`GET/POST /api/my-chart`（按 x-auth-token 认人，存 data/my-chart/<userId>.json）。
library;

import 'api_client.dart';

class MyChartApi {
  const MyChartApi();

  static const String path = '/api/my-chart';

  /// 读取当前账号保存的命盘（未选择时返回 null）。
  Future<Map<String, dynamic>?> fetch(String token) async {
    final json = await MjHttp.instance.getJson(path, token: token);
    if (json is! Map) return null;
    final chart = json['chart'];
    return chart is Map ? Map<String, dynamic>.from(chart) : null;
  }

  /// 保存或清除当前账号的命盘（chart 为 null 表示清除）。
  Future<void> save(String token, Map<String, dynamic>? chart) async {
    await MjHttp.instance.postJson(
      path,
      body: {'chart': chart},
      token: token,
    );
  }
}
