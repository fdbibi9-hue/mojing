/// 知识库（服务器提供，不打包）。
///
/// 对应服务器 `app/api/knowledge/dataset?name=<id>`，
/// 白名单固定五套：`bazi` / `meihua` / `huangji` / `tarot` / `face`。
/// 服务器只允许这五套，拒绝任意路径；客户端永远拿不到数据节点地址。
///
/// 缓存策略：资料体积小、更新少，落盘缓存 24 小时；
/// 进页面先读缓存秒开，再后台静默刷新。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'api_client.dart';

/// 资料集元信息（与服务器 `lib/knowledge-datasets.ts` 对齐）
class DatasetMeta {
  const DatasetMeta({
    required this.id,
    required this.name,
    required this.en,
    this.icon,
    this.source,
    this.desc,
    this.tags = const [],
    this.route,
    this.routeLabel,
  });

  final String id;
  final String name;
  final String en;
  final String? icon;
  final String? source;
  final String? desc;
  final List<String> tags;
  final String? route;
  final String? routeLabel;
}

/// 五套资料（顺序与服务器一致）
const List<DatasetMeta> kDatasetSets = [
  DatasetMeta(
    id: 'bazi',
    name: '八字古籍资料',
    en: 'BAZI TEXTS',
    icon: '八',
    source: '《子平真诠》《玉照定真经》《三命通会》',
    desc: '子平总纲、古籍原文与白话译文，按章节与页码收录，可用于对照四柱盘。',
    tags: ['东玄 · 命', '古籍原文', '白话译文'],
    route: '/bazi',
    routeLabel: '去排八字',
  ),
  DatasetMeta(
    id: 'meihua',
    name: '梅花易数资料',
    en: 'MEI HUA TEXTS',
    icon: '梅',
    desc: '梅花易数起卦、体用、互变与断辞，配合起卦页使用。',
    tags: ['东玄 · 占', '起卦', '断辞'],
    route: '/meihua',
    routeLabel: '去起梅花卦',
  ),
  DatasetMeta(
    id: 'huangji',
    name: '皇极经世资料',
    en: 'HUANGJI TEXTS',
    icon: '皇',
    desc: '元会运世推演与卦气表，用于长周期推演。',
    tags: ['东玄 · 运', '元会运世'],
    route: '/huangji',
    routeLabel: '去推皇极',
  ),
  DatasetMeta(
    id: 'tarot',
    name: '塔罗牌义',
    en: 'TAROT',
    icon: '塔',
    desc: '七十八张牌正逆位牌义与常见牌阵说明。',
    tags: ['西洋 · 占', '牌义', '牌阵'],
    route: '/tarot',
    routeLabel: '去抽塔罗',
  ),
  DatasetMeta(
    id: 'face',
    name: '面相手相',
    en: 'PHYSIOGNOMY',
    icon: '相',
    desc: '面相十二宫与手相主线图解，配合图像解读使用。',
    tags: ['东玄 · 相', '面相', '手相'],
    route: '/xiangshu',
    routeLabel: '去看相理',
  ),
];

/// 知识库数据
class DatasetPayload {
  const DatasetPayload({
    required this.id,
    required this.raw,
    required this.fromCache,
  });

  final String id;

  /// 原始 JSON（结构由各资料集自己决定，页面按 id 解析）
  final Map<String, dynamic> raw;

  /// true = 来自本地缓存（离线可用）
  final bool fromCache;
}

class KnowledgeApi {
  const KnowledgeApi();

  static const Duration _ttl = Duration(hours: 24);

  Future<File> _cacheFile(String id) async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}/knowledge');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/$id.json');
  }

  /// 读取资料。优先返回缓存（快），`forceRefresh` 时跳过缓存。
  Future<DatasetPayload> dataset(String id, {bool forceRefresh = false}) async {
    if (!kDatasetSets.any((e) => e.id == id)) {
      throw MjApiException(400, '/api/knowledge/dataset', '未知资料集 $id');
    }

    final f = await _cacheFile(id);

    if (!forceRefresh && await f.exists()) {
      final st = await f.stat();
      if (DateTime.now().difference(st.modified) < _ttl) {
        try {
          final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
          return DatasetPayload(id: id, raw: raw, fromCache: true);
        } catch (_) {
          // 缓存损坏，往下走网络
        }
      }
    }

    try {
      final data = await MjHttp.instance.getJson(
        '/api/knowledge/dataset',
        query: {'name': id},
        timeout: const Duration(seconds: 30),
      );
      final map = (data is Map<String, dynamic>) ? data : <String, dynamic>{'data': data};
      await f.writeAsString(jsonEncode(map));
      return DatasetPayload(id: id, raw: map, fromCache: false);
    } catch (e) {
      // 网络失败时，即使缓存过期也先给用户看（好过白屏）
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        return DatasetPayload(id: id, raw: raw, fromCache: true);
      }
      rethrow;
    }
  }
}
