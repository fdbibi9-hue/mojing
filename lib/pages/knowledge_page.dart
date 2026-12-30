/// 知识库 · 典籍与术数资料中心（v2.4.6 UI 重构）。
///
/// 设计目标：一眼看懂「这里有什么、每份资料是干嘛的」。
/// - 顶部：一句话用途说明 + 胶囊搜索栏 + 最近阅读（有记录时才展示）
/// - 导航：横向胶囊分类（全部 / 东方命理 / 西洋占星 / 古籍原典 / 紫微星曜 / 术数名录）
/// - 卡片：只保留标题、一句话中文用途与精简元信息，去掉冗余装饰、英文标签与信息堆砌。
library;

import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/classics.dart';
import '../data/knowledge.dart';
import '../design/tokens.dart';
import '../state/remote_config.dart';
import '../state/ux_copy.dart';
import '../remote/knowledge_api.dart' show DatasetMeta, KnowledgeApi, kDatasetSets;
import '../state/stores.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'bazi_page.dart';
import 'buqua_page.dart';
import 'chart_page.dart';
import 'dataset_page.dart';
import 'heming_page.dart';
import 'knowledge_star_page.dart';
import 'library_page.dart';
import 'methods/method_pages.dart';
import 'vedic_page.dart';

/// 知识库顶层分类。
enum KnowledgeCategory {
  all('全部', '常用典籍、古籍与紫微星曜一站速查'),
  eastern('东方命理', '八字、紫微、奇门、六壬、梅花与相术条文'),
  western('西洋占星', '塔罗 78 牌、占星、雷诺曼、卢恩与灵数'),
  classics('古籍原典', '离线内置公版古籍，随时翻阅原典与释义'),
  ziweiStars('紫微星曜', '14 主星 × 13 宫位逐宫精解速查'),
  systems('术数名录', '按东玄 / 西玄浏览各门术数定位与入口');

  const KnowledgeCategory(this.label, this.guide);
  final String label;
  final String guide;
}

/// 哪些体系已有专属资料页入口。
const Map<String, String> _knowledgeRoute = {
  'east-ming-ziwei': 'ziwei',
  'east-ming-bazi': 'bazi',
  'east-ming-huangji': 'huangji',
  'east-xiang-mianxiang': 'face',
  'east-xiang-shouxiang': 'face',
  'east-bu-meihua': 'meihua',
  'west-bu-tarot': 'tarot',
};

/// 为每套资料提炼清晰的一句话中文用途（说清「这是干嘛的 / 适合查什么」）。
String knowledgeDatasetPurpose(DatasetMeta set) {
  final desc = (set.desc ?? '').trim();
  if (desc.isNotEmpty) return desc;
  final src = (set.source ?? '').trim();
  if (src.isNotEmpty) return '收录 $src 核心条文与断法要义。';
  return '收录${set.name}核心要义，适合排盘后对照查阅。';
}

String knowledgeCategoryLabel(KnowledgeCategory c) {
  switch (c) {
    case KnowledgeCategory.eastern:
      return MjUxCopy.knowledgeEasternLabel;
    case KnowledgeCategory.western:
      return MjUxCopy.knowledgeWesternLabel;
    default:
      return c.label;
  }
}

List<KnowledgeCategory> knowledgeCategoriesOrdered() {
  final ids = RemoteConfigService.instance.config.uiModules.knowledgeCategories;
  final byName = {for (final c in KnowledgeCategory.values) c.name: c};
  final out = <KnowledgeCategory>[
    for (final id in ids)
      if (byName[id] != null) byName[id]!,
  ];
  if (out.isEmpty) return KnowledgeCategory.values.toList(growable: false);
  // append any missing so nothing disappears if server omits one
  for (final c in KnowledgeCategory.values) {
    if (!out.contains(c)) out.add(c);
  }
  return out;
}

/// 按分类筛选专题资料集（纯函数，便于测试）。
List<DatasetMeta> filterDatasetsByCategory(
  List<DatasetMeta> all,
  KnowledgeCategory category,
) {
  return switch (category) {
    KnowledgeCategory.eastern =>
      all.where((d) => d.category != '西玄').toList(growable: false),
    KnowledgeCategory.western =>
      all.where((d) => d.category == '西玄').toList(growable: false),
    _ => all,
  };
}

class KnowledgePage extends StatefulWidget {
  const KnowledgePage({super.key, this.onOpenShushu});

  /// 兼容旧调用：资料卡上的「去排盘」回调。留空时页面自行跳转。
  final void Function(String id)? onOpenShushu;

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class _KnowledgePageState extends State<KnowledgePage> {
  late Future<List<MjBook>> _booksFuture;
  final TextEditingController _search = TextEditingController();
  String _query = '';
  KnowledgeCategory _category = KnowledgeCategory.all;
  String? _dynamicCategory;
  List<DatasetMeta> _datasets = kDatasetSets;
  MjTradition? _systemTradition;
  String _selectedStar = kAllStars.first;
  List<KnowledgeRecentEntry> _recent = const [];
  List<_KnowHit> _cachedHits = const [];
  String _hitsStamp = '';

  @override
  void initState() {
    super.initState();
    _booksFuture = MjClassics.instance.load();
    _loadRecent();
    _loadRemoteDatasets();
  }

  /// 动态拉取服务端知识库目录：服务端新增任意西方术数或新分类时，无需发版自动展示。
  Future<void> _loadRemoteDatasets() async {
    if (const bool.fromEnvironment('FLUTTER_TEST')) return;
    try {
      final remote = await const KnowledgeApi().listDatasets();
      if (!mounted || remote.isEmpty) return;
      final byId = <String, DatasetMeta>{
        for (final d in kDatasetSets) d.id: d,
      };
      final merged = <DatasetMeta>[];
      final seen = <String>{};
      for (final d in remote) {
        if (seen.add(d.id)) merged.add(d);
      }
      for (final d in kDatasetSets) {
        if (seen.add(d.id)) merged.add(byId[d.id]!);
      }
      setState(() {
        _datasets = merged;
        _hitsStamp = '';
      });
    } catch (_) {
      // 离线或超时静默保留本地内置清单
    }
  }

  /// 服务端新增的自定义分类名（东玄/西玄已归入现有标签，其余新分类自动通用展示）。
  List<String> get _extraCategories {
    final out = <String>[];
    for (final d in _datasets) {
      final c = d.category.trim();
      if (c.isEmpty || c == '东玄' || c == '西玄') continue;
      if (!out.contains(c)) out.add(c);
    }
    return out;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final items = await KnowledgeRecentStore.load();
    if (!mounted) return;
    setState(() => _recent = items);
  }

  Future<void> _remember(KnowledgeRecentEntry entry) async {
    final items = await KnowledgeRecentStore.record(entry);
    if (!mounted) return;
    setState(() => _recent = items);
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _enterRoute(String route) {
    switch (route) {
      case '/chart':
        _push(const ChartPage());
      case '/bazi':
        _push(const BaziPage());
      case '/vedic':
        _push(const VedicPage());
      case '/heming':
        _push(const HemingPage());
      case '/buqua':
        _push(const BuquaPage());
      default:
        final id = kRouteToWorkbenchId[route];
        if (id != null) {
          if (widget.onOpenShushu != null) {
            widget.onOpenShushu!(id);
          } else {
            _push(buildMethodPage(id));
          }
        }
    }
  }

  void _enterSystem(MjSystemEntry e) {
    _remember(
      KnowledgeRecentEntry(
        id: 'system:${e.id}',
        kind: 'system',
        title: e.name,
        subtitle: '${traditionName(e.tradition)} · ${pillarName(e.pillar)}',
      ),
    );
    final knowledge = _knowledgeRoute[e.id];
    if (knowledge != null) {
      if (knowledge == 'ziwei') {
        _push(const KnowledgeStarPage(star: '紫微', topicKey: 'overview'));
      } else {
        _push(DatasetPage(initialId: knowledge, onOpenRoute: _enterRoute));
      }
      return;
    }
    final route = e.route;
    if (route == null) return;
    final note = trialNoteOf(e);
    if (note == null) {
      _enterRoute(route);
      return;
    }
    final id = kRouteToWorkbenchId[route];
    if (id == null) return;
    _push(buildMethodPage(id, trial: note));
  }

  void _openDataset(DatasetMeta set) {
    _remember(
      KnowledgeRecentEntry(
        id: 'dataset:${set.id}',
        kind: 'dataset',
        title: set.name,
        subtitle: '${set.category}典籍',
      ),
    );
    _push(DatasetPage(initialId: set.id, onOpenRoute: _enterRoute));
  }

  void _openBook(MjBook book) {
    _remember(
      KnowledgeRecentEntry(
        id: 'book:${book.slug}',
        kind: 'book',
        title: '《${book.title}》',
        subtitle: '${book.dynasty} · ${book.author}',
      ),
    );
    _push(LibraryBookPage(bookSlug: book.slug));
  }

  void _openTopic(String star, String topicKey) {
    final topic = topicOf(topicKey);
    _remember(
      KnowledgeRecentEntry(
        id: 'topic:$star|$topicKey',
        kind: 'topic',
        title: '$star · ${topic.label}',
        subtitle: topic.palaceLabel,
      ),
    );
    _push(KnowledgeStarPage(star: star, topicKey: topicKey));
  }

  void _openRecent(KnowledgeRecentEntry e, List<MjBook> books) {
    if (e.kind == 'system') {
      final id = e.id.replaceFirst('system:', '');
      for (final s in kSystems) {
        if (s.id == id) {
          _enterSystem(s);
          return;
        }
      }
      return;
    }
    if (e.kind == 'dataset') {
      final id = e.id.replaceFirst('dataset:', '');
      for (final set in _datasets) {
        if (set.id == id) {
          _openDataset(set);
          return;
        }
      }
      return;
    }
    if (e.kind == 'book') {
      final slug = e.id.replaceFirst('book:', '');
      for (final b in books) {
        if (b.slug == slug) {
          _openBook(b);
          return;
        }
      }
      _push(LibraryBookPage(bookSlug: slug));
      return;
    }
    if (e.kind == 'topic') {
      final raw = e.id.replaceFirst('topic:', '');
      final parts = raw.split('|');
      if (parts.length == 2) _openTopic(parts[0], parts[1]);
    }
  }

  List<_KnowHit> _searchHits(List<MjBook> books) {
    final q = _query.toLowerCase();
    if (q.isEmpty) return const [];
    final stamp = '$q|${books.length}';
    if (stamp == _hitsStamp) return _cachedHits;
    final hits = <_KnowHit>[];

    for (final set in _datasets) {
      final hay =
          '${set.name} ${set.desc ?? ''} ${set.source ?? ''} ${set.category}'
              .toLowerCase();
      if (hay.contains(q)) {
        hits.add(
          _KnowHit(
            kind: '专题典籍',
            title: set.name,
            purpose: knowledgeDatasetPurpose(set),
            meta: set.chunkCount > 0
                ? '${set.chunkCount} 条文 · ${set.category}'
                : set.category,
            onTap: () => _openDataset(set),
          ),
        );
      }
    }

    for (final b in books) {
      final hay = '${b.title} ${b.author} ${b.dynasty} ${b.intro}'
          .toLowerCase();
      if (hay.contains(q)) {
        hits.add(
          _KnowHit(
            kind: '古籍原典',
            title: '《${b.title}》',
            purpose: b.intro,
            meta: '${b.dynasty} · ${b.author}',
            onTap: () => _openBook(b),
          ),
        );
      }
    }

    for (final star in kAllStars) {
      final brief = kStarBrief[star] ?? '';
      if (star.toLowerCase().contains(q) || brief.toLowerCase().contains(q)) {
        hits.add(
          _KnowHit(
            kind: '紫微星曜',
            title: '$star星 · 命格总览',
            purpose: brief,
            meta: '13 宫位精解',
            onTap: () => _openTopic(star, 'overview'),
          ),
        );
      }
    }

    for (final e in kSystems) {
      final hay =
          '${e.name} ${e.desc} ${traditionName(e.tradition)} ${pillarName(e.pillar)}'
              .toLowerCase();
      if (hay.contains(q)) {
        hits.add(
          _KnowHit(
            kind: '术数名录',
            title: e.name,
            purpose: e.desc,
            meta: '${traditionName(e.tradition)} · ${pillarName(e.pillar)}',
            onTap: () => _enterSystem(e),
          ),
        );
      }
    }

    _hitsStamp = stamp;
    _cachedHits = hits;
    return hits;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MjBook>>(
      future: _booksFuture,
      builder: (context, snap) {
        final books = snap.data ?? const <MjBook>[];
        return MjPageShell(
          title: '知识库',
          subtitle: '查典籍、看流派、对照术数要义',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 搜索栏（顶部即用，无多余装饰头） ──
              _SearchBar(
                controller: _search,
                query: _query,
                onChanged: (v) => setState(() => _query = v.trim()),
                onClear: () {
                  _search.clear();
                  setState(() => _query = '');
                },
              ),

              // ── 最近阅读（仅在有记录且未搜索时显示） ──
              if (_query.isEmpty && _recent.isNotEmpty) ...[
                const SizedBox(height: MjGrid.s3),
                _RecentStrip(
                  items: _recent,
                  onTap: (e) => _openRecent(e, books),
                ),
              ],

              const SizedBox(height: MjGrid.s4),

              if (_query.isNotEmpty)
                _SearchResultList(query: _query, hits: _searchHits(books))
              else ...[
                // ── 横向胶囊分类导航 ──
                _CategoryBar(
                  selected: _category,
                  onSelected: (c) => setState(() => _category = c),
                ),
                const SizedBox(height: MjGrid.s2),
                Text(
                  _category.guide,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.caption,
                    height: 1.5,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s4),

                // ── 分类主体内容 ──
                switch (_category) {
                  KnowledgeCategory.all => _dynamicCategory != null
            ? _buildDatasetSection(
                _datasets
                    .where((d) => d.category.trim() == _dynamicCategory)
                    .toList(growable: false),
              )
            : _buildOverview(books),
                  KnowledgeCategory.eastern => _buildDatasetSection(
                    filterDatasetsByCategory(
                      kDatasetSets,
                      KnowledgeCategory.eastern,
                    ),
                  ),
                  KnowledgeCategory.western => _buildDatasetSection(
                    filterDatasetsByCategory(
                      kDatasetSets,
                      KnowledgeCategory.western,
                    ),
                  ),
                  KnowledgeCategory.classics => _buildClassicsSection(books),
                  KnowledgeCategory.ziweiStars => _buildZiweiStarsSection(),
                  KnowledgeCategory.systems => _buildSystemsSection(),
                },
              ],
            ],
          ),
        );
      },
    );
  }

  /// 「全部」视图：精简分区，一眼看清知识库三大块（专题典籍、古籍原典、紫微星曜）。
  Widget _buildOverview(List<MjBook> books) {
    final east = filterDatasetsByCategory(
      _datasets,
      KnowledgeCategory.eastern,
    );
    final west = filterDatasetsByCategory(
      _datasets,
      KnowledgeCategory.western,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockHeader(
          title: '东方命理与术数典籍',
          subtitle: '排盘后可直接对照条文与经典断法',
          actionLabel: '全部 ${east.length} 套',
          onAction: () => setState(() => _category = KnowledgeCategory.eastern),
        ),
        const SizedBox(height: MjGrid.s3),
        for (final set in east.take(4)) ...[
          _DatasetRowCard(set: set, onTap: () => _openDataset(set)),
          const SizedBox(height: MjGrid.s3),
        ],

        const SizedBox(height: MjGrid.s4),
        _BlockHeader(
          title: '西洋占星与牌卡典籍',
          subtitle: '塔罗、占星、雷诺曼、卢恩符文与灵数速查',
          actionLabel: '全部 ${west.length} 套',
          onAction: () => setState(() => _category = KnowledgeCategory.western),
        ),
        const SizedBox(height: MjGrid.s3),
        for (final set in west.take(4)) ...[
          _DatasetRowCard(set: set, onTap: () => _openDataset(set)),
          const SizedBox(height: MjGrid.s3),
        ],

        const SizedBox(height: MjGrid.s4),
        _BlockHeader(
          title: '古籍原典',
          subtitle: '离线内置公版原典，点开即读',
          actionLabel: '进古籍馆',
          onAction: () => _push(const LibraryPage()),
        ),
        const SizedBox(height: MjGrid.s3),
        if (books.isEmpty)
          const _EmptyHint(text: '正在加载离线古籍…')
        else
          for (final b in books) ...[
            _BookCard(book: b, onTap: () => _openBook(b)),
            const SizedBox(height: MjGrid.s3),
          ],

        const SizedBox(height: MjGrid.s4),
        _BlockHeader(
          title: '紫微十四主星速查',
          subtitle: '选一颗主星，对照 13 宫位要义',
          actionLabel: '展开 182 专题',
          onAction: () =>
              setState(() => _category = KnowledgeCategory.ziweiStars),
        ),
        const SizedBox(height: MjGrid.s3),
        Wrap(
          spacing: MjGrid.s2,
          runSpacing: MjGrid.s2,
          children: [
            for (final star in kAllStars)
              _StarChip(
                label: star,
                selected: false,
                onTap: () => _openTopic(star, 'overview'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildDatasetSection(List<DatasetMeta> sets) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final set in sets) ...[
          _DatasetRowCard(set: set, onTap: () => _openDataset(set)),
          const SizedBox(height: MjGrid.s3),
        ],
      ],
    );
  }

  Widget _buildClassicsSection(List<MjBook> books) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (books.isEmpty)
          const _EmptyHint(text: '正在加载离线古籍…')
        else
          for (final b in books) ...[
            _BookCard(book: b, onTap: () => _openBook(b)),
            const SizedBox(height: MjGrid.s3),
          ],
        const SizedBox(height: MjGrid.s2),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _push(const LibraryPage()),
            icon: const Icon(Icons.menu_book_rounded, size: 17),
            label: const Text('打开古籍馆完整目录'),
            style: OutlinedButton.styleFrom(
              foregroundColor: MjColors.goldBright,
              side: BorderSide(color: MjColors.goldLine),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: const StadiumBorder(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildZiweiStarsSection() {
    final brief = kStarBrief[_selectedStar] ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: MjGrid.s2,
          runSpacing: MjGrid.s2,
          children: [
            for (final star in kAllStars)
              _StarChip(
                label: star,
                selected: star == _selectedStar,
                onTap: () => setState(() => _selectedStar = star),
              ),
          ],
        ),
        const SizedBox(height: MjGrid.s4),
        MjPaperCard(
          padding: const EdgeInsets.all(MjGrid.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '$_selectedStar星',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: MjFont.h,
                      fontWeight: FontWeight.w600,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '13 宫位专题',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.tiny,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
              if (brief.isNotEmpty) ...[
                const SizedBox(height: MjGrid.s2),
                Text(
                  brief,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.caption,
                    height: 1.65,
                    color: MjColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        for (final topic in kTopics) ...[
          _TopicRowCard(
            star: _selectedStar,
            topic: topic,
            onTap: () => _openTopic(_selectedStar, topic.key),
          ),
          const SizedBox(height: MjGrid.s2),
        ],
      ],
    );
  }

  Widget _buildSystemsSection() {
    final items = kSystems
        .where(
          (e) => _systemTradition == null || e.tradition == _systemTradition,
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _MiniFilterChip(
              label: '全部 (${kSystems.length})',
              active: _systemTradition == null,
              onTap: () => setState(() => _systemTradition = null),
            ),
            const SizedBox(width: MjGrid.s2),
            _MiniFilterChip(
              label: '东玄',
              active: _systemTradition == MjTradition.east,
              onTap: () => setState(() => _systemTradition = MjTradition.east),
            ),
            const SizedBox(width: MjGrid.s2),
            _MiniFilterChip(
              label: '西玄',
              active: _systemTradition == MjTradition.west,
              onTap: () => setState(() => _systemTradition = MjTradition.west),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s3),
        for (final sys in items) ...[
          _SystemRowCard(
            entry: sys,
            hasDataset: _knowledgeRoute.containsKey(sys.id),
            onTap: (sys.route != null || _knowledgeRoute.containsKey(sys.id))
                ? () => _enterSystem(sys)
                : null,
          ),
          const SizedBox(height: MjGrid.s2),
        ],
      ],
    );
  }
}

// ── 顶部搜索栏 ───────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MjColors.inkCard,
        borderRadius: BorderRadius.circular(MjRadius.pill),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.35),
          width: 0.9,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: MjGrid.s3),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 18, color: MjColors.textMuted),
          const SizedBox(width: MjGrid.s2),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 14,
                color: MjColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: '搜索典籍、古籍、紫微星曜或术数…',
                hintStyle: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13.5,
                  color: MjColors.textMuted,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (query.isNotEmpty)
            GestureDetector(
              onTap: onClear,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: MjColors.textMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── 最近阅读横条 ─────────────────────────────────────────────────────────────

class _RecentStrip extends StatelessWidget {
  const _RecentStrip({required this.items, required this.onTap});

  final List<KnowledgeRecentEntry> items;
  final ValueChanged<KnowledgeRecentEntry> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: MjGrid.s2),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Center(
              child: Text(
                '最近阅读',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.tiny,
                  color: MjColors.textMuted,
                ),
              ),
            );
          }
          final item = items[index - 1];
          return GestureDetector(
            onTap: () => onTap(item),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: MjColors.inkRaised,
                borderRadius: BorderRadius.circular(MjRadius.pill),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.25),
                  width: 0.7,
                ),
              ),
              child: Center(
                child: Text(
                  item.title,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── 横向胶囊分类栏 ───────────────────────────────────────────────────────────

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.selected,
    required this.onSelected,
    this.extraCategories = const [],
    this.selectedDynamic,
    this.onSelectDynamic,
  });

  final KnowledgeCategory selected;
  final ValueChanged<KnowledgeCategory> onSelected;
  final List<String> extraCategories;
  final String? selectedDynamic;
  final ValueChanged<String>? onSelectDynamic;

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: MjMotion.micro,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? MjColors.goldBright : MjColors.inkCard,
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.3),
            width: 0.85,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? MjColors.textOnGold : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final cat in knowledgeCategoriesOrdered()) ...[
            _chip(
              cat.label,
              selectedDynamic == null && cat == selected,
              () => onSelected(cat),
            ),
            const SizedBox(width: MjGrid.s2),
          ],
          for (final dyn in extraCategories) ...[
            _chip(
              dyn,
              selectedDynamic == dyn,
              () => onSelectDynamic?.call(dyn),
            ),
            const SizedBox(width: MjGrid.s2),
          ],
        ],
      ),
    );
  }
}

// ── 分区小标题 ───────────────────────────────────────────────────────────────

class _BlockHeader extends StatelessWidget {
  const _BlockHeader({
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.only(left: MjGrid.s2, bottom: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.goldBright,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: MjColors.goldBright,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── 极简高可读专题典籍卡片 ───────────────────────────────────────────────────

class _DatasetRowCard extends StatelessWidget {
  const _DatasetRowCard({required this.set, required this.onTap});

  final DatasetMeta set;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final purpose = knowledgeDatasetPurpose(set);
    final meta = set.chunkCount > 0
        ? '${set.category} · ${set.chunkCount} 条目'
        : set.category;
    return GestureDetector(
      onTap: onTap,
      child: MjPaperCard(
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: MjColors.goldBright.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.35),
                  width: 0.7,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                (set.icon != null && set.icon!.isNotEmpty)
                    ? set.icon!
                    : set.name.substring(0, 1),
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 17,
                  color: MjColors.goldBright,
                ),
              ),
            ),
            const SizedBox(width: MjGrid.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          set.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: MjColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      Text(
                        meta,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: MjFont.tiny,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    purpose,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      height: 1.5,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MjGrid.s1),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 古籍原典卡片 ─────────────────────────────────────────────────────────────

class _BookCard extends StatelessWidget {
  const _BookCard({required this.book, required this.onTap});

  final MjBook book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = '${book.dynasty} · ${book.author} · ${book.chapters.length} 卷';
    return GestureDetector(
      onTap: onTap,
      child: MjPaperCard(
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: MjColors.jade.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MjColors.jade.withValues(alpha: 0.35),
                  width: 0.7,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.auto_stories_rounded,
                size: 18,
                color: MjColors.jade,
              ),
            ),
            const SizedBox(width: MjGrid.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '《${book.title}》',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.tiny,
                      color: MjColors.textMuted,
                    ),
                  ),
                  if (book.intro.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      book.intro.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        height: 1.5,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: MjGrid.s1),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 紫微星曜胶囊与宫位行 ─────────────────────────────────────────────────────

class _StarChip extends StatelessWidget {
  const _StarChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? MjColors.goldBright : MjColors.inkCard,
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: selected
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.3),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? MjColors.textOnGold : MjColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _TopicRowCard extends StatelessWidget {
  const _TopicRowCard({
    required this.star,
    required this.topic,
    required this.onTap,
  });

  final String star;
  final MjTopic topic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MjPaperCard(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$star · ${topic.label}',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '对应${topic.palaceLabel}要义与古籍对照',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: MjColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

// ── 术数名录极简行 ───────────────────────────────────────────────────────────

class _MiniFilterChip extends StatelessWidget {
  const _MiniFilterChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? MjColors.goldBright.withValues(alpha: 0.16)
              : MjColors.inkCard,
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.25),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12.5,
            color: active ? MjColors.goldBright : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SystemRowCard extends StatelessWidget {
  const _SystemRowCard({
    required this.entry,
    required this.hasDataset,
    required this.onTap,
  });

  final MjSystemEntry entry;
  final bool hasDataset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final actionText = hasDataset
        ? '看资料'
        : entry.route != null
        ? '去排盘'
        : '典籍研习';
    final interactive = onTap != null;

    return GestureDetector(
      onTap: onTap,
      child: MjPaperCard(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: MjColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      Text(
                        '${traditionName(entry.tradition)} · ${pillarName(entry.pillar)}',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: MjFont.tiny,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.45,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MjGrid.s3),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionText,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: interactive
                          ? MjColors.goldBright
                          : MjColors.textMuted,
                    ),
                  ),
                  if (interactive)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: MjColors.goldBright,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 搜索结果列表 ─────────────────────────────────────────────────────────────

class _KnowHit {
  const _KnowHit({
    required this.kind,
    required this.title,
    required this.purpose,
    required this.meta,
    required this.onTap,
  });

  final String kind;
  final String title;
  final String purpose;
  final String meta;
  final VoidCallback onTap;
}

class _SearchResultList extends StatelessWidget {
  const _SearchResultList({required this.query, required this.hits});

  final String query;
  final List<_KnowHit> hits;

  @override
  Widget build(BuildContext context) {
    if (hits.isEmpty) {
      return _EmptyHint(text: '未找到与「$query」相关的典籍或术数');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '共找到 ${hits.length} 条相关内容',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12.5,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        for (final hit in hits) ...[
          GestureDetector(
            onTap: hit.onTap,
            child: MjPaperCard(
              padding: const EdgeInsets.all(MjGrid.s4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: MjColors.goldBright.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(
                                  MjRadius.pill,
                                ),
                              ),
                              child: Text(
                                hit.kind,
                                style: TextStyle(
                                  fontFamily: MjFont.sans,
                                  fontSize: 10.5,
                                  color: MjColors.goldBright,
                                ),
                              ),
                            ),
                            const SizedBox(width: MjGrid.s2),
                            Expanded(
                              child: Text(
                                hit.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: MjFont.serif,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  color: MjColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          hit.purpose,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13,
                            height: 1.5,
                            color: MjColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hit.meta,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: MjFont.tiny,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: MjGrid.s1),
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s2),
        ],
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s4,
        vertical: MjGrid.s6,
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13.5,
            color: MjColors.textMuted,
          ),
        ),
      ),
    );
  }
}
