/// 典籍资料库 —— 完整收录 14 套结构化典籍（西玄 6 套 + 东玄 8 套）。
///
/// 通过 `/api/knowledge/dataset?list=1` 与 `?name=<id>&q=<关键词>` 读取与检索，
/// 24 小时本机缓存兜底；页面只做阅读与检索，不在这里排盘或自动触发解读。
library;

import '../ui_kit.dart';

import '../design/tokens.dart';
import '../remote/knowledge_api.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';

class _Item {
  const _Item({
    required this.key,
    required this.title,
    required this.source,
    required this.text,
    required this.tag,
    this.page,
  });

  final String key;
  final String title;
  final String source;
  final String text;
  final String tag;
  final String? page;
}

String? _pageLabel(dynamic start, dynamic end) {
  final s = start is num ? start.toInt() : null;
  final e = end is num ? end.toInt() : null;
  if (s == null || s == 0) return null;
  if (e != null && e != s) return '第 $s–$e 页';
  return '第 $s 页';
}

List<_Item> _normalize(Map<String, dynamic> raw) {
  final out = <_Item>[];
  final source = (raw['source'] ?? '典籍资料库').toString();

  final core = raw['core'];
  if (core is String && core.trim().isNotEmpty) {
    out.add(_Item(
      key: 'core-str',
      title: '本门总纲',
      source: source,
      text: core.trim(),
      tag: '总纲',
    ));
  } else if (core is List) {
    for (var i = 0; i < core.length; i++) {
      final e = core[i];
      if (e is! Map) continue;
      final text = (e['text'] ?? '').toString();
      if (text.isEmpty) continue;
      out.add(_Item(
        key: 'core-$i',
        title: (e['title'] ?? '总纲').toString(),
        source: (e['source'] ?? source).toString(),
        text: text,
        tag: '总纲',
      ));
    }
  }

  final cards = raw['cards'];
  if (cards is List) {
    for (var i = 0; i < cards.length; i++) {
      final c = cards[i];
      if (c is! Map) continue;
      final text = (c['text'] ?? '').toString();
      if (text.isEmpty) continue;
      out.add(_Item(
        key: 'card-${c['id'] ?? i}',
        title: (c['name'] ?? c['id'] ?? '第 ${i + 1} 张').toString(),
        source: (c['book_name'] ?? source).toString(),
        text: text,
        tag: '牌义',
      ));
    }
  }

  final chunks = raw['chunks'];
  if (chunks is List) {
    for (var i = 0; i < chunks.length; i++) {
      final c = chunks[i];
      if (c is! Map) continue;
      final text = (c['text'] ?? '').toString();
      if (text.isEmpty) continue;
      out.add(_Item(
        key: 'chunk-${c['id'] ?? i}',
        title: (c['title'] ?? '典籍条文').toString(),
        source: (c['source'] ?? source).toString(),
        text: text,
        tag: '条文',
        page: _pageLabel(c['page_start'], c['page_end']),
      ));
    }
  }

  return out;
}

class DatasetPage extends StatefulWidget {
  const DatasetPage({
    super.key,
    this.initialId = 'tarot',
    this.initialQuery,
    this.onOpenRoute,
  });

  final String initialId;

  /// 从命盘关键词/知识库快捷入口带入的初始检索词；空则正常浏览。
  final String? initialQuery;
  final void Function(String route)? onOpenRoute;

  @override
  State<DatasetPage> createState() => _DatasetPageState();
}

class _DatasetPageState extends State<DatasetPage> {
  static const KnowledgeApi _api = KnowledgeApi();

  List<DatasetMeta> _sets = kDatasetSets;
  String _category = '全部';
  late String _setId = widget.initialId;
  final TextEditingController _query = TextEditingController();

  List<_Item> _items = const [];
  bool _loading = true;
  bool _searching = false;
  String? _error;
  int _limit = 30;
  final Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    final initialMeta = kDatasetSets.firstWhere(
      (e) => e.id == widget.initialId,
      orElse: () => kDatasetSets.first,
    );
    _setId = initialMeta.id;
    final q = (widget.initialQuery ?? '').trim();
    if (q.isNotEmpty) _query.text = q;
    _loadCatalogAndDataset(initialQuery: q.isEmpty ? null : q);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogAndDataset({String? initialQuery}) async {
    _api.listDatasets().then((list) {
      if (!mounted) return;
      if (list.isNotEmpty) setState(() => _sets = list);
    });
    await _load(remoteQuery: initialQuery);
  }

  DatasetMeta get _meta =>
      _sets.firstWhere((e) => e.id == _setId, orElse: () => _sets.first);

  List<DatasetMeta> get _visibleSets {
    if (_category == '全部') return _sets;
    return _sets.where((e) => e.category == _category).toList();
  }

  Future<void> _load({bool forceRefresh = false, String? remoteQuery}) async {
    setState(() {
      if (remoteQuery != null) {
        _searching = true;
        _loading = false;
        _items = const [];
        _limit = 30;
        _open.clear();
      } else {
        _loading = true;
        _items = const [];
        _limit = 30;
        _open.clear();
      }
      _error = null;
    });
    try {
      final payload = await _api.dataset(
        _setId,
        forceRefresh: forceRefresh,
        query: remoteQuery,
      );
      if (!mounted) return;
      setState(() {
        _items = _normalize(payload.raw);
        _loading = false;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '资料暂未连接成功，请检查网络后重试。\n$e';
        _loading = false;
        _searching = false;
      });
    }
  }

  void _choose(String id) {
    if (id == _setId) return;
    _query.clear();
    setState(() => _setId = id);
    _load();
  }

  void _switchCategory(String cat) {
    if (cat == _category) return;
    setState(() {
      _category = cat;
      final vis = _visibleSets;
      if (vis.isNotEmpty && !vis.any((e) => e.id == _setId)) {
        _setId = vis.first.id;
        _query.clear();
        _load();
      }
    });
  }

  List<_Item> get _filtered {
    final key = _query.text.trim().toLowerCase();
    if (key.isEmpty) return _items;
    return _items
        .where((e) =>
            '${e.title} ${e.source} ${e.text}'.toLowerCase().contains(key))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta;
    final visibleSets = _visibleSets;
    final filtered = _filtered;
    final shown = filtered.take(_limit).toList();
    final westCount = _sets.where((e) => e.category == '西玄').length;
    final eastCount = _sets.where((e) => e.category == '东玄').length;

    return MjPageShell(
      title: '典籍资料库',
      subtitle: '${meta.category}典籍 · 知识库',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 分类胶囊分段（全部 / 西玄 / 东玄） ──
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: MjColors.inkRaised,
              borderRadius: BorderRadius.circular(MjRadius.pill),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.22),
              ),
            ),
            child: Row(
              children: [
                _CatPill(
                  label: '全部 (${_sets.length})',
                  active: _category == '全部',
                  onTap: () => _switchCategory('全部'),
                ),
                _CatPill(
                  label: '西玄 ($westCount)',
                  active: _category == '西玄',
                  onTap: () => _switchCategory('西玄'),
                ),
                _CatPill(
                  label: '东玄 ($eastCount)',
                  active: _category == '东玄',
                  onTap: () => _switchCategory('东玄'),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          // ── 资料集选择器 ──
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final s in visibleSets)
                GestureDetector(
                  onTap: () => _choose(s.id),
                  child: AnimatedContainer(
                    duration: MjMotion.micro,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      color: s.id == _setId
                          ? MjColors.goldBright
                          : MjColors.inkCard,
                      border: Border.all(
                        color: s.id == _setId
                            ? MjColors.goldBright
                            : MjColors.goldLine.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (s.icon != null) ...[
                          Text(
                            s.icon!,
                            style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: s.id == _setId
                                  ? MjColors.textOnGold
                                  : MjColors.goldBright,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          s.name,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            fontWeight: s.id == _setId
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: s.id == _setId
                                ? MjColors.textOnGold
                                : MjColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 当前资料集封面卡片 ──
          MjPaperCard(
            padding: const EdgeInsets.all(MjGrid.s5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        color: MjColors.goldLine.withValues(alpha: 0.14),
                      ),
                      child: Text(
                        '${meta.category} · ${meta.en}',
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 10,
                          letterSpacing: 1.0,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (meta.route != null && widget.onOpenRoute != null)
                      GestureDetector(
                        onTap: () => widget.onOpenRoute!(meta.route!),
                        child: Text(
                          '${meta.routeLabel ?? '去排盘'} →',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: MjColors.goldBright,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: MjGrid.s2),
                Text(
                  meta.name,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 22,
                    height: 1.25,
                    color: MjColors.textPrimary,
                  ),
                ),
                if (meta.source != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '来源：${meta.source}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.goldLine,
                    ),
                  ),
                ],
                if (meta.desc != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    meta.desc!,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      height: 1.7,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 关键词搜索条（支持服务端检索） ──
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (v) => _load(remoteQuery: v.trim().isEmpty ? null : v.trim()),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13.5,
                    color: MjColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: '检索本套典籍关键词（回车直查完整库）',
                    hintStyle: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      color: MjColors.textMuted,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: MjColors.textMuted,
                    ),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: MjColors.textMuted,
                            ),
                            onPressed: () {
                              _query.clear();
                              _load();
                            },
                          ),
                    filled: true,
                    fillColor: MjColors.inkRaised,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(MjRadius.inner),
                      borderSide: BorderSide(
                        color: MjColors.goldLine.withValues(alpha: 0.22),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(MjRadius.inner),
                      borderSide: BorderSide(
                        color: MjColors.goldLine.withValues(alpha: 0.22),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(MjRadius.inner),
                      borderSide: BorderSide(color: MjColors.goldBright),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              MjPillButton(
                label: _searching ? '检索中' : '搜索',
                onPressed: _searching
                    ? null
                    : () => _load(
                          remoteQuery: _query.text.trim().isEmpty
                              ? null
                              : _query.text.trim(),
                        ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),

          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s6),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
            )
          else if (_error != null)
            MjPaperCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _error!,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      height: 1.65,
                      color: MjColors.error,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  MjPillButton(
                    label: '重新加载',
                        onPressed: () => _load(forceRefresh: true),
                  ),
                ],
              ),
            )
          else if (shown.isEmpty)
            MjPaperCard(
              child: Text(
                '当前筛选下没有匹配的条文，可以换一个关键词或清空搜索。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else ...[
            Text(
              '共 ${filtered.length} 条典籍内容',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            for (final item in shown) ...[
              _ArticleCard(
                item: item,
                expanded: _open.contains(item.key) || item.text.length <= 220,
                onToggle: () => setState(() {
                  if (_open.contains(item.key)) {
                    _open.remove(item.key);
                  } else {
                    _open.add(item.key);
                  }
                }),
              ),
              const SizedBox(height: MjGrid.s3),
            ],
            if (filtered.length > shown.length)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: MjGrid.s2),
                  child: MjPillButton(
                    label: '加载更多（剩余 ${filtered.length - shown.length} 条）',
                    onPressed: () => setState(() => _limit += 30),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _CatPill extends StatelessWidget {
  const _CatPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: MjMotion.micro,
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            color: active ? MjColors.goldBright : Colors.transparent,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? MjColors.textOnGold : MjColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({
    required this.item,
    required this.expanded,
    required this.onToggle,
  });

  final _Item item;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final canFold = item.text.length > 220;
    final body = (!canFold || expanded)
        ? item.text
        : '${item.text.substring(0, 220)}…';

    return MjPaperCard(
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: MjColors.goldLine.withValues(alpha: 0.14),
                ),
                child: Text(
                  item.tag,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.title,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              if (item.page != null)
                Text(
                  item.page!,
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 10.5,
                    color: MjColors.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          SelectableText(
            body,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13.5,
              height: 1.85,
              color: MjColors.textSecondary,
            ),
          ),
          if (canFold) ...[
            const SizedBox(height: MjGrid.s2),
            GestureDetector(
              onTap: onToggle,
              child: Text(
                expanded ? '收起全文' : '展开全文',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.goldBright,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
