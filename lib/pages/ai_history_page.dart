import '../ui_kit.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import '../state/copy_text.dart';

/// AI 解读历史：本地保存的每一次解读记录（按账号分桶，最多 100 条）。
class AiHistoryPage extends StatefulWidget {
  const AiHistoryPage({super.key});

  @override
  State<AiHistoryPage> createState() => _AiHistoryPageState();
}

class _AiHistoryPageState extends State<AiHistoryPage> {
  List<AiHistoryEntry> _items = const [];
  bool _loading = true;
  bool _started = false;
  String _scope = 'guest';
  final _search = TextEditingController();
  String _query = '';
  String _filter = 'all';
  String _personFilter = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _scope = AppScope.of(context).user?.id ?? 'guest';
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final items = await AiHistoryStore.load(scope: _scope);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    await AiHistoryStore.clear(scope: _scope);
    await _load();
  }

  String _bucket(AiHistoryEntry e) {
    final m = e.method;
    if (m == 'ziwei' || m.startsWith('ziwei')) return 'ziwei';
    if (m == 'bazi' || m.startsWith('bazi')) return 'bazi';
    if (m == 'vedic' || m.startsWith('vedic')) return 'vedic';
    if (m == 'heming') return 'heming';
    if (m == 'buqua') return 'buqua';
    return 'shushu';
  }

  /// 按「人」分组：优先命盘姓名/合盘双方；旧记录没有 person 时归入「未命名」。
  String _personOf(AiHistoryEntry e) {
    final p = (e.person ?? '').trim();
    return p.isEmpty ? '未命名' : p;
  }

  List<MapEntry<String, List<AiHistoryEntry>>> _grouped(List<AiHistoryEntry> list) {
    final map = <String, List<AiHistoryEntry>>{};
    for (final e in list) {
      map.putIfAbsent(_personOf(e), () => <AiHistoryEntry>[]).add(e);
    }
    final groups = map.entries.map((en) {
      final sorted = [...en.value]..sort((a, b) {
          if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
          return b.at.compareTo(a.at);
        });
      return MapEntry(en.key, sorted);
    }).toList();
    groups.sort((a, b) {
      final ta = a.value.isEmpty ? 0 : a.value.first.at;
      final tb = b.value.isEmpty ? 0 : b.value.first.at;
      return tb.compareTo(ta);
    });
    return groups;
  }

  /// 当前搜索与术数分类下、尚未按人筛选的记录。
  List<AiHistoryEntry> get _baseFiltered {
    final q = _query.toLowerCase();
    return _items.where((e) {
      if (_filter == 'pinned' && !e.pinned) return false;
      if (_filter != 'all' && _filter != 'pinned' && _bucket(e) != _filter) {
        return false;
      }
      if (q.isEmpty) return true;
      final hay =
          '${e.person ?? ''} ${e.title} ${e.method} ${e.snippet} ${e.text} ${e.model ?? ''}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  List<String> get _people {
    final counts = <String, int>{};
    for (final e in _baseFiltered) {
      final p = _personOf(e);
      counts[p] = (counts[p] ?? 0) + 1;
    }
    final list = counts.keys.toList();
    list.sort((a, b) {
      final byCount = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      if (byCount != 0) return byCount;
      if (a == '未命名') return 1;
      if (b == '未命名') return -1;
      return a.compareTo(b);
    });
    return list;
  }

  List<AiHistoryEntry> get _visible {
    final filtered = _baseFiltered.where((e) {
      return _personFilter.isEmpty || _personOf(e) == _personFilter;
    }).toList();
    return [
      ...filtered.where((e) => e.pinned),
      ...filtered.where((e) => !e.pinned),
    ];
  }

  int _count(String filter) {
    if (filter == 'all') return _items.length;
    if (filter == 'pinned') return _items.where((e) => e.pinned).length;
    return _items.where((e) => _bucket(e) == filter).length;
  }

  Future<void> _togglePin(AiHistoryEntry e) async {
    await AiHistoryStore.togglePin(e.id, scope: _scope);
    await _load();
  }

  Future<void> _copy(AiHistoryEntry e) async {
    AppScope.maybeRead(context)?.triggerHaptic();
    await copyToClipboard(e.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制解读全文',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _copyAll() async {
    final visible = _visible;
    if (visible.isEmpty) return;
    final now = DateTime.now();
    final b = StringBuffer()
      ..writeln('墨荆 AI 解读历史（${visible.length} 条）')
      ..writeln('导出时间：${_fmt(now.millisecondsSinceEpoch)}');
    for (final g in _grouped(visible)) {
      b.writeln('\n【${g.key}】');
      for (final e in g.value) {
        final title = e.title.isEmpty ? e.method : e.title;
        b.writeln('${_fmt(e.at)} · $title（${_modeLabel(e.mode)}）');
        b.writeln(e.text.trim());
        b.writeln('---');
      }
    }
    AppScope.maybeRead(context)?.triggerHaptic();
    await copyToClipboard(b.toString());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '已复制 ${visible.length} 条解读记录',
            style: const TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return MjPageShell(
      title: 'AI 解读历史',
      subtitle: '按人分组 · 本机保存 · 最多 ${AiHistoryStore.max} 条',
      actions: [
        if (_visible.isNotEmpty)
          TextButton(
            key: const ValueKey('ai-history-copy-all'),
            onPressed: _copyAll,
            child: Text(
              '复制全部',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                color: MjColors.goldBright,
              ),
            ),
          ),
        if (_items.isNotEmpty)
          TextButton(
            onPressed: _clear,
            child: Text(
              '清空',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                color: MjColors.goldLine,
              ),
            ),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.28),
              ),
              color: MjColors.goldBright.withValues(alpha: 0.04),
            ),
            child: Row(
              children: [
                Icon(Icons.search, size: 16, color: MjColors.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    key: const ValueKey('ai-history-search'),
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v.trim()),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      color: MjColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '搜索姓名 / 标题 / 正文 / 术数',
                      hintStyle: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ),
                ),
                if (_query.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                    child: Icon(
                      Icons.close,
                      size: 15,
                      color: MjColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in const [
                  ('all', '全部'),
                  ('pinned', '收藏'),
                  ('ziwei', '紫微'),
                  ('bazi', '八字'),
                  ('vedic', '吠陀'),
                  ('heming', '合盘'),
                  ('buqua', '卜卦'),
                  ('shushu', '术数'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _filter = f.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          color: _filter == f.$1
                              ? MjColors.goldBright.withValues(alpha: 0.16)
                              : MjColors.goldBright.withValues(alpha: 0.04),
                          border: Border.all(
                            color: _filter == f.$1
                                ? MjColors.goldBright
                                : MjColors.goldLine.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Text(
                          '${f.$2} ${_count(f.$1)}',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 11.5,
                            fontWeight: _filter == f.$1
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: _filter == f.$1
                                ? MjColors.goldBright
                                : MjColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_people.isNotEmpty) ...[
            const SizedBox(height: MjGrid.s2),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _personChip('', '全部人', _baseFiltered.length),
                  for (final p in _people)
                    _personChip(
                      p,
                      p,
                      _baseFiltered.where((e) => _personOf(e) == p).length,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: MjGrid.s3),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s8),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: MjColors.goldLine,
                  ),
                ),
              ),
            )
          else if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s8),
              child: Text(
                '还没有 AI 解读记录。做一次 AI 解读后，这里会按人归档留下记录。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  height: 1.8,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s6),
              child: Text(
                _query.isEmpty ? '当前筛选下没有记录。' : '没有找到匹配「$_query」的记录。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  height: 1.8,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else
            ..._groupedWidgets(visible),
        ],
      ),
    );
  }

  Widget _personChip(String value, String label, int count) {
    final active = _personFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        key: ValueKey('ai-history-person-${value.isEmpty ? 'all' : value}'),
        onTap: () => setState(() => _personFilter = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            color: active
                ? MjColors.goldBright.withValues(alpha: 0.16)
                : MjColors.surfaceSubtle.withValues(alpha: 0.55),
            border: Border.all(
              color: active
                  ? MjColors.goldBright
                  : MjColors.goldLine.withValues(alpha: 0.22),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_outline_rounded,
                size: 13,
                color: active ? MjColors.goldBright : MjColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                '$label $count',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? MjColors.goldBright : MjColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _groupedWidgets(List<AiHistoryEntry> visible) {
    final out = <Widget>[];
    for (final g in _grouped(visible)) {
      out.add(
        Padding(
          padding: EdgeInsets.only(
            top: out.isEmpty ? 0 : MjGrid.s3,
            bottom: MjGrid.s2,
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: MjColors.goldLine.withValues(alpha: 0.12),
                  border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.3)),
                ),
                child: Icon(Icons.person_outline_rounded, size: 15, color: MjColors.goldBright),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  g.key,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '${g.value.length} 条',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 10,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
      for (final e in g.value) out.add(_tile(e));
    }
    return out;
  }

  Widget _tile(AiHistoryEntry e) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: MjPaperCard(
        onTap: () => _show(e),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.title.isEmpty ? e.method : e.title,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  _modeLabel(e.mode),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.tiny,
                    color: MjColors.goldBright,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              e.snippet,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  _fmt(e.at),
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 9,
                    color: MjColors.textMuted,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _togglePin(e),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      e.pinned ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 18,
                      color: e.pinned
                          ? MjColors.goldBright
                          : MjColors.textMuted,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => _copy(e),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '复制全文',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: MjFont.tiny,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    await AiHistoryStore.remove(e.id, scope: _scope);
                    await _load();
                  },
                  child: Text(
                    '删除',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.tiny,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _show(AiHistoryEntry e) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final state = AppScope.maybeOf(ctx) ?? AppScope.maybeOf(context);
        final eyeCare = state?.eyeCareMode ?? false;
        final paper = eyeCare ? MjColors.eyeCarePaper : null;
        final ink = eyeCare ? MjColors.eyeCareInk : MjColors.textSecondary;
        return MjGlassSheet(
          padding: EdgeInsets.zero,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MjGrid.s5,
                MjGrid.s3,
                MjGrid.s5,
                MjGrid.s4,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_personOf(e)} · ${e.title.isEmpty ? e.method : e.title} · ${_modeLabel(e.mode)}',
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 17,
                            color: eyeCare
                                ? MjColors.eyeCareInk
                                : MjColors.textPrimary,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _copy(e),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Text(
                            '复制全文',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              color: MjColors.goldBright,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(),
                        child: Icon(
                          Icons.close,
                          size: 18,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _fmt(e.at),
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 9,
                      color: MjColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  Flexible(
                    child: Container(
                      width: double.infinity,
                      padding: eyeCare
                          ? const EdgeInsets.all(12)
                          : EdgeInsets.zero,
                      decoration: paper == null
                          ? null
                          : BoxDecoration(
                              color: paper,
                              borderRadius: BorderRadius.circular(12),
                            ),
                      child: SingleChildScrollView(
                        child: Text(
                          e.text,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13.5,
                            height: 1.8,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static String _modeLabel(String mode) => switch (mode) {
    'exclusive' => '墨荆专属',
    'full' => '完整',
    _ => '快速',
  };

  static String _fmt(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }
}
