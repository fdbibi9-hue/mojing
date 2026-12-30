/// 知识库（服务器提供，不打包）。
///
/// 对应服务器 `/api/knowledge/dataset`：
/// - `?list=1` 返回全部 14 套资料目录与分类（西玄 6 套 + 东玄 8 套）
/// - `?name=<id>` 返回完整 core + chunks（落盘缓存 24 小时）
/// - `?name=<id>&q=<关键词>` 按关键词在服务端检索过滤条文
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
    this.category = '东玄',
    this.icon,
    this.source,
    this.desc,
    this.tags = const [],
    this.chunkCount = 0,
    this.route,
    this.routeLabel,
  });

  final String id;
  final String name;
  final String en;
  final String category;
  final String? icon;
  final String? source;
  final String? desc;
  final List<String> tags;
  final int chunkCount;
  final String? route;
  final String? routeLabel;

  factory DatasetMeta.fromJson(Map<String, dynamic> j) {
    final rawTags = j['tags'];
    return DatasetMeta(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      en: (j['en'] ?? '').toString(),
      category: (j['category'] ?? '东玄').toString(),
      icon: j['icon']?.toString(),
      source: j['source']?.toString(),
      desc: j['desc']?.toString(),
      tags: rawTags is List ? rawTags.map((e) => e.toString()).toList() : const [],
      chunkCount: j['chunkCount'] is num ? (j['chunkCount'] as num).toInt() : 0,
      route: j['route']?.toString(),
      routeLabel: j['routeLabel']?.toString(),
    );
  }
}

/// 全部 14 套资料（西玄 6 套 + 东玄 8 套，顺序与服务器一致）
const List<DatasetMeta> kDatasetSets = [
  // ── 西玄（6 套） ──
  DatasetMeta(
    id: 'tarot',
    name: '塔罗 78 牌与经典牌阵',
    en: 'TAROT TEXTS',
    category: '西玄',
    icon: '塔',
    source: '《塔罗葵花宝典》与 78 牌牌阵增补',
    desc: '78 张大小阿卡纳正逆位速查、四元素、宫廷牌与凯尔特十字/三牌时间线/爱情/二选一牌阵断法。',
    tags: ['西玄 · 卜', '78 张', '经典牌阵'],
    chunkCount: 43,
    route: '/tarot',
    routeLabel: '去抽塔罗',
  ),
  DatasetMeta(
    id: 'western_astro',
    name: '古典与现代西洋占星',
    en: 'WESTERN ASTROLOGY',
    category: '西玄',
    icon: '星',
    source: '《古典占星导论》《现代占星学全书》《相位与行运精要》',
    desc: '十二星座原型、十大行星庙旺落陷、后天十二宫位详义、五大主要相位、行运推运与合盘核心法则。',
    tags: ['西玄 · 命', '庙旺落陷', '相位行运'],
    chunkCount: 8,
    route: '/astrology',
    routeLabel: '去排占星盘',
  ),
  DatasetMeta(
    id: 'lenormand',
    name: '雷诺曼 36 牌全解',
    en: 'LENORMAND 36',
    category: '西玄',
    icon: '雷',
    source: '《雷诺曼36牌实战全书》《大桌牌阵解牌指南》',
    desc: '36 张雷诺曼完整牌义、吉凶中性分类，以及双牌、三牌、九宫格与大桌牌阵组合语法。',
    tags: ['西玄 · 卜', '36 张', '组合语法'],
    chunkCount: 5,
    route: '/lenormand',
    routeLabel: '去抽雷诺曼',
  ),
  DatasetMeta(
    id: 'runes',
    name: '北欧卢恩 24 符文',
    en: 'ELDER FUTHARK RUNES',
    category: '西玄',
    icon: '符',
    source: '《古弗萨克24卢恩符文典籍》《北欧符文占卜实务》',
    desc: '弗雷、海姆达尔、提尔三组共 24 枚古弗萨克符文正逆位含义，及单符文/诺伦三阵/五符文十字阵。',
    tags: ['西玄 · 卜', '24 符文', '北欧传统'],
    chunkCount: 4,
    route: '/runes',
    routeLabel: '去抽卢恩',
  ),
  DatasetMeta(
    id: 'numerology',
    name: '生命灵数与卡巴拉生命之树',
    en: 'NUMEROLOGY & KABBALAH',
    category: '西玄',
    icon: '数',
    source: '《毕达哥拉斯生命灵数全解》《卡巴拉生命之树导论》',
    desc: '1–9 与三大师数 11/22/33 生命路径、九年流年数算法周期，以及卡巴拉生命之树十质点对应。',
    tags: ['西玄 · 命', '大师数', '生命之树'],
    chunkCount: 5,
    route: '/numerology',
    routeLabel: '去算灵数',
  ),
  DatasetMeta(
    id: 'astro_dice',
    name: '占星骰子三维速断',
    en: 'ASTROLOGY DICE',
    category: '西玄',
    icon: '骰',
    source: '《占星骰子三维速断实务》',
    desc: '12 行星与南北交 × 12 星座 × 12 宫位三维组合速断法则、尊贵加权与高频问事范例。',
    tags: ['西玄 · 卜', '三维速断', '问事范例'],
    chunkCount: 3,
    route: '/astro_dice',
    routeLabel: '去掷占星骰',
  ),

  // ── 东玄（8 套） ──
  DatasetMeta(
    id: 'ziwei',
    name: '紫微格局与星曜资料',
    en: 'ZIWEI TEXTS',
    category: '东玄',
    icon: '紫',
    source: '《紫微斗数全书》《紫微斗数全集》《中州派讲义》',
    desc: '紫府同宫、机月同梁、杀破狼、日月并明等经典格局条件、四化法则与现代解读。',
    tags: ['东玄 · 命', '经典格局', '四化飞星'],
    chunkCount: 16,
    route: '/',
    routeLabel: '去排紫微',
  ),
  DatasetMeta(
    id: 'bazi',
    name: '八字古籍资料',
    en: 'BAZI TEXTS',
    category: '东玄',
    icon: '八',
    source: '《子平真诠》《玉照定真经》《三命通会》',
    desc: '子平总纲、十神精论、十天干喜忌与经典格局，按章节与页码收录，可用于对照四柱盘。',
    tags: ['东玄 · 命', '古籍原文', '十神格局'],
    chunkCount: 280,
    route: '/bazi',
    routeLabel: '去排八字',
  ),
  DatasetMeta(
    id: 'qimen',
    name: '奇门遁甲实用资料',
    en: 'QI MEN TEXTS',
    category: '东玄',
    icon: '奇',
    source: '《奇门遁甲统宗》《御定奇门宝鉴》《神奇之门》',
    desc: '九星八门八神速查、十干克应吉凶格与求财合作出行等实用择事断语。',
    tags: ['东玄 · 卜', '九星八门', '择事断语'],
    chunkCount: 8,
    route: '/qimen',
    routeLabel: '去起奇门局',
  ),
  DatasetMeta(
    id: 'liuyao',
    name: '六爻纳甲实断资料',
    en: 'LIU YAO TEXTS',
    category: '东玄',
    icon: '爻',
    source: '《增删卜易》《卜筮正宗》《黄金策》',
    desc: '六亲取用、世应关系、动变进退神、旬空月破与应期推断五大法则。',
    tags: ['东玄 · 卜', '六亲世应', '动变应期'],
    chunkCount: 6,
    route: '/liuyao',
    routeLabel: '去起六爻卦',
  ),
  DatasetMeta(
    id: 'meihua',
    name: '梅花易数资料',
    en: 'MEI HUA TEXTS',
    category: '东玄',
    icon: '梅',
    source: '《梅花易数白话解》',
    desc: '梅花易数起卦、体用、互变与断辞，配合起卦页使用。',
    tags: ['东玄 · 占', '起卦', '断辞'],
    chunkCount: 40,
    route: '/meihua',
    routeLabel: '去起梅花卦',
  ),
  DatasetMeta(
    id: 'zeji',
    name: '择吉通书与太岁常识',
    en: 'ZE JI TEXTS',
    category: '东玄',
    icon: '吉',
    source: '《协纪辨方书》《玉匣记》《象吉通书》',
    desc: '十二建除、黄黑道十二神、大事择吉要诀与流年犯太岁平和调适指南。',
    tags: ['东玄 · 历', '建除黄道', '太岁调适'],
    chunkCount: 6,
    route: '/almanac',
    routeLabel: '去看黄历',
  ),
  DatasetMeta(
    id: 'huangji',
    name: '皇极经世资料',
    en: 'HUANGJI TEXTS',
    category: '东玄',
    icon: '皇',
    source: '《皇极经世通变（易通变）》',
    desc: '元会运世推演与卦气表，用于长周期推演。',
    tags: ['东玄 · 运', '元会运世'],
    chunkCount: 160,
    route: '/huangji',
    routeLabel: '去推皇极',
  ),
  DatasetMeta(
    id: 'face',
    name: '面相手相资料',
    en: 'PHYSIOGNOMY',
    category: '东玄',
    icon: '相',
    source: '《麻衣神相》《紫微面相学》《面相手相宝典》',
    desc: '面相十二宫与手相主线图解，配合图像解读使用。',
    tags: ['东玄 · 相', '面相', '手相'],
    chunkCount: 120,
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

  /// 解析 `/api/knowledge/dataset?list=1` 的响应。
  static List<DatasetMeta> parseMetaList(Map<String, dynamic> json) {
    final raw = json['datasets'];
    if (raw is! List) return kDatasetSets;
    final parsed = <DatasetMeta>[];
    for (final item in raw) {
      if (item is Map<String, dynamic>) {
        final m = DatasetMeta.fromJson(item);
        if (m.id.isNotEmpty) parsed.add(m);
      } else if (item is Map) {
        final m = DatasetMeta.fromJson(Map<String, dynamic>.from(item));
        if (m.id.isNotEmpty) parsed.add(m);
      }
    }
    return parsed.isEmpty ? kDatasetSets : parsed;
  }

  /// 获取最新资料库目录（网络失败时自动回退内置 14 套清单）。
  Future<List<DatasetMeta>> listDatasets() async {
    try {
      final data = await MjHttp.instance.getJson(
        '/api/knowledge/dataset',
        query: const {'list': '1'},
        timeout: const Duration(seconds: 15),
      );
      if (data is Map<String, dynamic>) {
        return parseMetaList(data);
      }
      if (data is Map) {
        return parseMetaList(Map<String, dynamic>.from(data));
      }
    } catch (_) {}
    return kDatasetSets;
  }

  Future<File> _cacheFile(String id) async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}/knowledge');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/$id.json');
  }

  /// 读取资料。优先返回缓存（快），`forceRefresh` 时跳过缓存。
  /// 当传入非空 `query` 时，直接调用服务端 `?name=<id>&q=<关键词>` 检索。
  Future<DatasetPayload> dataset(
    String id, {
    bool forceRefresh = false,
    String? query,
  }) async {
    final cleanQuery = (query ?? '').trim();
    if (cleanQuery.isNotEmpty) {
      try {
        final data = await MjHttp.instance.getJson(
          '/api/knowledge/dataset',
          query: {'name': id, 'q': cleanQuery},
          timeout: const Duration(seconds: 20),
        );
        final map = (data is Map<String, dynamic>)
            ? data
            : <String, dynamic>{'data': data};
        return DatasetPayload(id: id, raw: map, fromCache: false);
      } catch (_) {
        // 离线时回退到整包缓存再由页面本地过滤
      }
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
      final map = (data is Map<String, dynamic>)
          ? data
          : <String, dynamic>{'data': data};
      await f.writeAsString(jsonEncode(map));
      return DatasetPayload(id: id, raw: map, fromCache: false);
    } catch (e) {
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        return DatasetPayload(id: id, raw: raw, fromCache: true);
      }
      rethrow;
    }
  }
}
