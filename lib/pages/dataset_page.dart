/// 术数专题资料 —— 对齐网页端 `/knowledge-datasets`。
///
/// 五套资料（八字 / 梅花 / 皇极 / 塔罗 / 面相手相）都由服务器提供，
/// 客户端只调 `/api/knowledge/dataset?name=<id>`，落盘缓存 24 小时。
/// 页面只做检索与原文展示，不在这里排盘、也不做命理推断。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../remote/knowledge_api.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

/// 归一化后的一条资料。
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
  final source = (raw['source'] ?? '资料库').toString();

  final core = raw['core'];
  if (core is List) {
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
        title: (c['title'] ?? '原文').toString(),
        source: (c['source'] ?? source).toString(),
        text: text,
        tag: '原文',
        page: _pageLabel(c['page_start'], c['page_end']),
      ));
    }
  }
  return out;
}

String _shortSource(String source, [int max = 52]) =>
    source.length <= max ? source : '${source.substring(0, max)}…';

class DatasetPage extends StatefulWidget {
  const DatasetPage({
    super.key,
    this.initialId = 'bazi',
    this.onOpenRoute,
  });

  final String initialId;

  /// 资料卡上的「去排盘」回调（route 形如 /bazi）。
  final void Function(String route)? onOpenRoute;

  @override
  State<DatasetPage> createState() => _DatasetPageState();
}

class _DatasetPageState extends State<DatasetPage> {
  static const KnowledgeApi _api = KnowledgeApi();

  late String _setId = widget.initialId;
  final TextEditingController _query = TextEditingController();

  Map<String, dynamic>? _raw;
  List<_Item> _items = const [];
  bool _loading = true;
  String? _error;
  int _limit = 30;
  final Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  DatasetMeta get _meta =>
      kDatasetSets.firstWhere((e) => e.id == _setId, orElse: () => kDatasetSets.first);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _raw = null;
      _items = const [];
      _limit = 30;
      _open.clear();
      _query.clear();
    });
    try {
      final payload = await _api.dataset(_setId);
      if (!mounted) return;
      setState(() {
        _raw = payload.raw;
        _items = _normalize(payload.raw);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '资料还没有连接上。请检查网络后重试。\n$e';
        _loading = false;
      });
    }
  }

  void _choose(String id) {
    if (id == _setId) return;
    setState(() => _setId = id);
    _load();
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
    final filtered = _filtered;
    final shown = filtered.take(_limit).toList();
    final longText = TextStyle(
      fontFamily: MjFont.sans,
      fontSize: 12.5,
      height: 1.95,
      color: MjColors.textSecondary,
    );

    return MjPageShell(
      title: '术数专题资料',
      subtitle: 'KNOWLEDGE · ${meta.en}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Text(
              '← 返回知识库',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                letterSpacing: 0.6,
                color: MjColors.goldLine,
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          // 资料集封面
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(MjGrid.s5),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  MjColors.goldLine.withValues(alpha: 0.14),
                  MjColors.inkCard.withValues(alpha: 0.72),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(MjRadius.inner),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.28),
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -18,
                  top: -30,
                  child: Text(
                    meta.icon ?? '书',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 112,
                      height: 1,
                      color: MjColors.goldLine.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KNOWLEDGE · ${meta.en}',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 9,
                        letterSpacing: 2.6,
                        color: MjColors.goldLine,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      meta.name,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 24,
                        height: 1.3,
                        letterSpacing: 1.2,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    if (meta.desc != null) ...[
                      const SizedBox(height: MjGrid.s2),
                      Text(
                        meta.desc!,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          height: 1.85,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                    if (meta.tags.isNotEmpty) ...[
                      const SizedBox(height: MjGrid.s3),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final tag in meta.tags)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: MjColors.goldLine.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(MjRadius.pill),
                                border: Border.all(
                                  color: MjColors.goldLine.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontFamily: MjFont.sans,
                                  fontSize: 9.5,
                                  color: MjColors.goldLine,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: MjGrid.s3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '来源：${_shortSource(meta.source ?? '资料库')}',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10.5,
                              height: 1.5,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ),
                        if (meta.route != null && widget.onOpenRoute != null)
                          GestureDetector(
                            onTap: () => widget.onOpenRoute!(meta.route!),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: MjColors.inkCard,
                                borderRadius: BorderRadius.circular(MjRadius.pill),
                                border: Border.all(
                                  color: MjColors.goldLine.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                '${meta.routeLabel ?? '去使用'} →',
                                style: TextStyle(
                                  fontFamily: MjFont.sans,
                                  fontSize: 11,
                                  color: MjColors.goldLine,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          // 资料集切换
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final set in kDatasetSets)
                GestureDetector(
                  onTap: () => _choose(set.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: set.id == _setId
                          ? MjColors.goldLine.withValues(alpha: 0.12)
                          : MjColors.inkCard,
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      border: Border.all(
                        color: set.id == _setId
                            ? MjColors.goldLine.withValues(alpha: 0.5)
                            : MjColors.goldLine.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Text(
                      '${set.icon ?? '书'} · '
                      '${set.name.replaceAll('资料', '').replaceAll('古籍', '')}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        color: set.id == _setId
                            ? MjColors.goldBright
                            : MjColors.textMuted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),

          // 搜索
          TextField(
            controller: _query,
            onChanged: (_) => setState(() => _limit = 30),
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              color: MjColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: '搜篇名、宫位、牌名或原文关键词…',
              hintStyle: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
              filled: true,
              fillColor: MjColors.inkCard,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s3,
                vertical: MjGrid.s3,
              ),
              suffixIcon: _query.text.isEmpty
                  ? null
                  : GestureDetector(
                      onTap: () => setState(() {
                        _query.clear();
                        _limit = 30;
                      }),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: MjColors.textMuted,
                      ),
                    ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                borderSide: BorderSide(
                  color: MjColors.goldLine.withValues(alpha: 0.2),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                borderSide: BorderSide(color: MjColors.goldLine),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                _raw != null
                    ? '共 ${_items.length} 条 · 当前 ${filtered.length} 条'
                    : _loading
                        ? '正在读取资料…'
                        : '—',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: MjColors.textMuted,
                ),
              ),
              const Spacer(),
              Text(
                _query.text.trim().isEmpty ? '按原文顺序' : '按关键词筛选',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s10),
              child: MjLoading(message: '正在连接资料库'),
            )
          else if (_error != null)
            MjPaperCard(
              child: Column(
                children: [
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.9,
                      color: MjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  MjPillButton(label: '重试', onPressed: _load),
                ],
              ),
            )
          else
            MjPaperCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  if (shown.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: MjGrid.s8),
                      child: Text(
                        '没有匹配条目，换个关键词试试。',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ),
                  for (var i = 0; i < shown.length; i++) ...[
                    _ItemTile(
                      item: shown[i],
                      open: _open.contains(shown[i].key),
                      onToggle: () => setState(() {
                        final key = shown[i].key;
                        if (!_open.remove(key)) _open.add(key);
                      }),
                      textStyle: longText,
                    ),
                    if (i != shown.length - 1)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: MjGrid.s3),
                        child: MjHairLine(opacity: 0.1),
                      ),
                  ],
                  if (filtered.length > shown.length)
                    GestureDetector(
                      onTap: () => setState(() => _limit += 30),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: MjColors.goldLine.withValues(alpha: 0.14),
                            ),
                          ),
                        ),
                        child: Text(
                          '继续加载 · 还有 ${filtered.length - shown.length} 条 ↓',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            letterSpacing: 0.8,
                            color: MjColors.goldLine,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

          const SizedBox(height: MjGrid.s4),
          Text(
            '资料由主服务器受控只读接口提供，原始文件与日志在数据节点；客户端不直接暴露数据节点。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              height: 1.85,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s8),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.open,
    required this.onToggle,
    required this.textStyle,
  });

  final _Item item;
  final bool open;
  final VoidCallback onToggle;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final long = item.text.length > 260;
    final body = open || !long ? item.text : '${item.text.substring(0, 260)}…';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MjGrid.s3,
        MjGrid.s3,
        MjGrid.s3,
        MjGrid.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: MjColors.goldLine.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  item.tag,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 9.5,
                    color: MjColors.goldLine,
                  ),
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              Expanded(
                child: Text(
                  '${item.source}${item.page != null ? ' · ${item.page}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 9.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 14.5,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(body, style: textStyle),
          if (long)
            GestureDetector(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  open ? '收起原文 ↑' : '展开原文 ↓',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.goldLine,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
