/// 术数目录：东玄 / 西玄 · 命 / 相 / 卜，网页端 1:1 对齐。
///
/// 数据源唯一：`lib/data/catalog.dart`（与网页 lib/catalog.ts 同源，66 门全登记）。
/// 只描述"有什么、在哪里、是否可用"：可用（live）的直接进排盘/专属页，
/// 未完成的标"正在开发 / 资料收集中 / 暂不开放"，不伪造功能。
library;

import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../design/tokens.dart';
import '../state/stores.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'buqua_page.dart';
import 'dataset_page.dart';
import 'heming_page.dart';
import 'methods/method_pages.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.onOpenShushu,
    required this.onOpenMainChart,
  });

  final ValueChanged<String> onOpenShushu;

  /// 'ziwei' | 'bazi' | 'vedic'
  final ValueChanged<String> onOpenMainChart;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  MjTradition _tradition = MjTradition.east;
  MjPillar? _pillar;
  final _search = TextEditingController();
  String _query = '';
  bool _liveOnly = false;
  List<String> _favIds = const [];

  @override
  void initState() {
    super.initState();
    _loadFavs();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadFavs() async {
    final ids = await CatalogFavStore.load();
    if (!mounted) return;
    setState(() => _favIds = ids);
  }

  Future<void> _toggleFav(MjSystemEntry e) async {
    final next = await CatalogFavStore.toggle(e.id);
    if (!mounted) return;
    setState(() => _favIds = next);
  }

  bool _matchesQuery(MjSystemEntry e) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    final hay =
        '${e.name} ${e.desc} ${e.group} ${traditionName(e.tradition)} ${pillarName(e.pillar)}'
            .toLowerCase();
    return hay.contains(q);
  }

  List<MjSystemEntry> _cachedList = const [];
  List<MjSystemEntry> _cachedFavs = const [];
  int _cachedLive = 0;
  String _listStamp = '';

  void _rebuildLists() {
    final stamp =
        '$_tradition|$_pillar|$_query|$_liveOnly|${_favIds.join(',')}';
    if (stamp == _listStamp) return;
    _listStamp = stamp;
    final source = _query.isEmpty
        ? filterSystems(_tradition, _pillar)
        : [
            for (final e in kSystems)
              if (_pillar == null || e.pillar == _pillar) e,
          ];
    _cachedList = [
      for (final e in source)
        if (_matchesQuery(e) && (!_liveOnly || e.status == MjSystemStatus.live))
          e,
    ];
    final byId = {for (final e in kSystems) e.id: e};
    _cachedFavs = [
      for (final id in _favIds)
        if (byId[id] case final e?)
          if (_matchesQuery(e) &&
              (!_liveOnly || e.status == MjSystemStatus.live))
            e,
    ];
    _cachedLive =
        _cachedList.where((e) => e.status == MjSystemStatus.live).length;
  }

  List<MjSystemEntry> get _list {
    _rebuildLists();
    return _cachedList;
  }

  List<MjSystemEntry> get _favEntries {
    _rebuildLists();
    return _cachedFavs;
  }

  int get _liveCount {
    _rebuildLists();
    return _cachedLive;
  }

  /// 该条目在本 App 里是否可进入（专属页 / 工作台 二者之一）。
  ///
  /// 2026-12-13 起**不再按状态封入口**：整理中的体系也让它进得去——
  /// 进去看到的是借用同一套排盘要素的试运行结果，并在页面顶部注明口径。
  /// 「暂不开放」只影响口径说明的措辞，不影响能否点开。
  bool _enterable(MjSystemEntry e) {
    final route = e.route;
    if (route == null) return false;
    const dedicated = {'/chart', '/bazi', '/vedic', '/heming', '/buqua'};
    if (dedicated.contains(route)) return true;
    return kRouteToWorkbenchId.containsKey(route);
  }

  /// 同法脉说明：条目自身没有专属页时，交代它借用哪一门已开放的排盘。
  ///
  /// 只有**同一法脉**才允许借用（如「京房易」之于六爻、「沈氏玄空学」之于玄空），
  /// 找不到同法脉的，宁可让入口失效，也不许挂到别的门上——那是假精度。
  /// 试运行说明：口径统一放在 data/catalog.dart，知识库共用同一份。
  String? _trialNote(MjSystemEntry e) => trialNoteOf(e);

  void _open(MjSystemEntry e) {
    final route = e.route;
    if (route == null || !_enterable(e)) return;
    switch (route) {
      case '/chart':
        widget.onOpenMainChart('ziwei');
      case '/bazi':
        widget.onOpenMainChart('bazi');
      case '/vedic':
        widget.onOpenMainChart('vedic');
      case '/heming':
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const HemingPage()));
      case '/buqua':
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const BuquaPage()));
      default:
        final id = kRouteToWorkbenchId[route];
        if (id == null) return;
        final note = _trialNote(e);
        if (note == null) {
          widget.onOpenShushu(id);
        } else {
          // 试运行条目自带口径说明，直接在这个栈里打开，避免把说明丢掉
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => buildMethodPage(id, trial: note)),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final live = _liveCount;

    return MjPageShell(
      title: '术数目录',
      subtitle: '东玄 · 西玄全览',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 导览说明 ──
          Text(
            '东玄与西玄各分命、相、卜。当前目录 ${list.length} 门，'
            '$live 门按本门口径独立排盘；其余与同法脉开同一张盘，'
            '进入后页面顶部会写明师承关系。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 统计条 ──
          MjPaperCard(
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
                        '${list.length}'.padLeft(2, '0'),
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 24,
                          color: MjColors.goldBright,
                          fontFeatures: MjFont.tabularNums,
                        ),
                      ),
                      Text(
                        '门 · 当前列表',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 32,
                  color: MjColors.goldLine.withValues(alpha: 0.15),
                ),
                const SizedBox(width: MjGrid.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$live'.padLeft(2, '0'),
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 24,
                          color: MjColors.goldBright,
                          fontFeatures: MjFont.tabularNums,
                        ),
                      ),
                      Text(
                        '门 · 可直接排盘',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '命 · 相 · 卜',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 13,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 实时搜索 ──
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
                    key: const ValueKey('catalog-search'),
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
                      hintText: '搜索术数名 / 简介 / 东玄西玄 / 命相卜',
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
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _liveOnly = !_liveOnly),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _liveOnly
                          ? MjColors.goldBright
                          : MjColors.goldLine.withValues(alpha: 0.25),
                    ),
                    color: _liveOnly
                        ? MjColors.goldBright.withValues(alpha: 0.16)
                        : null,
                  ),
                  child: Text(
                    '仅看可用',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      fontWeight: _liveOnly ? FontWeight.w600 : FontWeight.w400,
                      color: _liveOnly
                          ? MjColors.goldBright
                          : MjColors.textSecondary,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _query.isEmpty ? '点星标或长按即可收藏' : '正在检索全部 66 门',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          if (_favEntries.isNotEmpty) ...[
            const SizedBox(height: MjGrid.s4),
            Text(
              '常用收藏',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: MjGrid.s2),
            for (var i = 0; i < _favEntries.length; i++)
              RepaintBoundary(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s2),
                  child: _CatRow(
                    item: _favEntries[i],
                    index: i,
                    enterable: _enterable(_favEntries[i]),
                    favored: true,
                    onTap: () => _open(_favEntries[i]),
                    onToggleFav: () => _toggleFav(_favEntries[i]),
                  ),
                ),
              ),
          ],
          const SizedBox(height: MjGrid.s4),

          // ── 典籍资料库醒目入口（14 套西玄 + 东玄） ──
          GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DatasetPage(
                    initialId: _tradition == MjTradition.west ? 'tarot' : 'ziwei',
                  ),
                ),
              );
            },
            child: MjPaperCard(
              padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s4,
                vertical: MjGrid.s3,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: MjColors.goldLine.withValues(alpha: 0.14),
                    ),
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 18,
                      color: MjColors.goldBright,
                    ),
                  ),
                  const SizedBox(width: MjGrid.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '典籍资料库 · 14 套',
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 15,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '西玄 6 套（塔罗/占星/雷诺曼/卢恩/灵数/骰子）与东玄 8 套直查',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 11.5,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: MjColors.goldLine,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          // ── 东玄 / 西玄 胶囊分段控制 ──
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
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _tradition = MjTradition.east;
                      _pillar = null;
                    }),
                    child: AnimatedContainer(
                      duration: MjMotion.micro,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        color: _tradition == MjTradition.east
                            ? MjColors.goldBright
                            : Colors.transparent,
                      ),
                      child: Text(
                        '东玄',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 14,
                          fontWeight: _tradition == MjTradition.east
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _tradition == MjTradition.east
                              ? MjColors.textOnGold
                              : MjColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _tradition = MjTradition.west;
                      _pillar = null;
                    }),
                    child: AnimatedContainer(
                      duration: MjMotion.micro,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        color: _tradition == MjTradition.west
                            ? MjColors.goldBright
                            : Colors.transparent,
                      ),
                      child: Text(
                        '西玄',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 14,
                          fontWeight: _tradition == MjTradition.west
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: _tradition == MjTradition.west
                              ? MjColors.textOnGold
                              : MjColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 命 / 相 / 卜 筛选 ──
          Row(
            children: [
              _pillarChip('全部', null),
              const SizedBox(width: MjGrid.s2),
              for (final p in MjPillar.values) ...[
                _pillarChip(pillarName(p), p),
                const SizedBox(width: MjGrid.s2),
              ],
            ],
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 条目列表 ──
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s4),
              child: Text(
                _query.isEmpty ? '当前筛选下没有术数。' : '没有找到匹配「$_query」的术数。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: MjGrid.s3,
                mainAxisSpacing: MjGrid.s3,
                childAspectRatio: 1.12,
              ),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final item = list[i];
                return RepaintBoundary(
                  child: _CatGridCard(
                    item: item,
                    enterable: _enterable(item),
                    favored: _favIds.contains(item.id),
                    onTap: () => _open(item),
                    onToggleFav: () => _toggleFav(item),
                  ),
                );
              },
            ),

          const SizedBox(height: MjGrid.s4),
          Text(
            '标注「仅研习」的几门依赖家传条文库（铁板、邵子神数一类），条文未收录，'
            '不硬凑结果。其余全部可排盘，结果由本地引擎算出，不靠网络。'
            '所有内容仅供传统文化研究与娱乐参考。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              height: 1.7,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillarChip(String label, MjPillar? p) {
    final on = _pillar == p;
    return GestureDetector(
      onTap: () => setState(() => _pillar = p),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: on
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.25),
          ),
          color: on ? MjColors.goldBright.withValues(alpha: 0.16) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12.5,
            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            color: on ? MjColors.goldBright : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

// ── 传统卡片 ──

class _CatGridCard extends StatelessWidget {
  const _CatGridCard({
    required this.item,
    required this.enterable,
    required this.favored,
    required this.onTap,
    required this.onToggleFav,
  });

  final MjSystemEntry item;
  final bool enterable;
  final bool favored;
  final VoidCallback onTap;
  final VoidCallback onToggleFav;

  @override
  Widget build(BuildContext context) {
    final badge = item.name.isNotEmpty ? item.name.substring(0, 1) : '术';
    return GestureDetector(
      onTap: enterable ? onTap : null,
      child: Opacity(
        opacity: enterable ? 1 : 0.56,
        child: Container(
          padding: const EdgeInsets.all(MjGrid.s3),
          decoration: BoxDecoration(
            color: MjColors.inkCard,
            borderRadius: BorderRadius.circular(MjRadius.inner),
            border: Border.all(
              color: item.status == MjSystemStatus.live
                  ? MjColors.goldLine.withValues(alpha: 0.28)
                  : MjColors.goldLine.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      color: MjColors.goldLine.withValues(alpha: 0.12),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 14,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: onToggleFav,
                    child: Icon(
                      favored ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 16,
                      color: favored ? MjColors.goldBright : MjColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s2),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  item.desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
              Row(
                children: [
                  Text(
                    '${pillarName(item.pillar)} · ${item.group}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      color: MjColors.goldLine,
                    ),
                  ),
                  const Spacer(),
                  if (item.status == MjSystemStatus.live)
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 13,
                      color: MjColors.goldBright,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatRow extends StatelessWidget {
  const _CatRow({
    required this.item,
    required this.index,
    required this.enterable,
    required this.onTap,
    required this.onToggleFav,
    this.favored = false,
  });

  final MjSystemEntry item;
  final int index;
  final bool enterable;
  final bool favored;
  final VoidCallback onTap;
  final VoidCallback onToggleFav;

  @override
  Widget build(BuildContext context) {
    final live = item.status == MjSystemStatus.live;
    return Opacity(
      opacity: live ? 1 : 0.72,
      child: GestureDetector(
        onLongPress: onToggleFav,
        child: MjPaperCard(
          padding: const EdgeInsets.symmetric(
            horizontal: MjGrid.s4,
            vertical: MjGrid.s3,
          ),
          onTap: enterable ? onTap : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 11,
                    color: MjColors.textMuted,
                    fontFeatures: MjFont.tabularNums,
                  ),
                ),
              ),
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  item.name.characters.first,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 13,
                    color: MjColors.goldLine,
                  ),
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          item.name,
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 15,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: MjGrid.s2),
                        Text(
                          item.group,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        height: 1.5,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggleFav,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Icon(
                        favored
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 18,
                        color: favored
                            ? MjColors.goldBright
                            : MjColors.textMuted,
                      ),
                    ),
                  ),
                  Text(
                    statusLabel(item.status),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: live ? MjColors.goldBright : MjColors.textMuted,
                    ),
                  ),
                  if (enterable) ...[
                    const SizedBox(height: 2),
                    Text(
                      '进入 →',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
