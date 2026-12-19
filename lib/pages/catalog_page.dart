/// 术数目录：东玄 / 西玄 · 命 / 相 / 卜，网页端 1:1 对齐。
///
/// 数据源唯一：`lib/data/catalog.dart`（与网页 lib/catalog.ts 同源，66 门全登记）。
/// 只描述"有什么、在哪里、是否可用"：可用（live）的直接进排盘/专属页，
/// 未完成的标"正在开发 / 资料收集中 / 暂不开放"，不伪造功能。
library;

import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../design/tokens.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'buqua_page.dart';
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

  List<MjSystemEntry> get _list => filterSystems(_tradition, _pillar);
  int get _liveCount => _list.where((e) => e.status == MjSystemStatus.live).length;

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
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HemingPage()),
        );
      case '/buqua':
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const BuquaPage()),
        );
      default:
        final id = kRouteToWorkbenchId[route];
        if (id == null) return;
        final note = _trialNote(e);
        if (note == null) {
          widget.onOpenShushu(id);
        } else {
          // 试运行条目自带口径说明，直接在这个栈里打开，避免把说明丢掉
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => buildMethodPage(id, trial: note),
            ),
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
      subtitle: 'CATALOG · EAST / WEST',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 页头 ──
          Text(
            '03 / CATALOG',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                letterSpacing: 2.6,
                color: MjColors.goldBright.withValues(alpha: 0.75)),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '术数目录',
            style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 30,
                color: MjColors.textPrimary),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '东玄与西玄各分命、相、卜。当前目录 ${list.length} 门，'
            '$live 门按本门口径独立排盘；其余与同法脉开同一张盘，'
            '进入后页面顶部会写明师承关系。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.7,
                color: MjColors.textSecondary),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 统计条 ──
          MjPaperCard(
            padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s4, vertical: MjGrid.s3),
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
                            fontFeatures: MjFont.tabularNums),
                      ),
                      Text('门 · 当前列表',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10,
                              color: MjColors.textMuted)),
                    ],
                  ),
                ),
                Container(
                    width: 1,
                    height: 32,
                    color: MjColors.goldLine.withValues(alpha: 0.15)),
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
                            fontFeatures: MjFont.tabularNums),
                      ),
                      Text('门 · 可直接排盘',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10,
                              color: MjColors.textMuted)),
                    ],
                  ),
                ),
                Text(
                  '命 · 相 · 卜',
                  style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 13,
                      color: MjColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 东玄 / 西玄 ──
          Row(
            children: [
              Expanded(
                child: _TraditionCard(
                  mark: '玄',
                  name: '东玄',
                  en: 'EASTERN TRADITION',
                  note: '中国传统术数 · 命相卜',
                  count: kSystems
                      .where((e) => e.tradition == MjTradition.east)
                      .length,
                  active: _tradition == MjTradition.east,
                  onTap: () => setState(() {
                    _tradition = MjTradition.east;
                    _pillar = null;
                  }),
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: _TraditionCard(
                  mark: '秘',
                  name: '西玄',
                  en: 'WESTERN TRADITION',
                  note: '西方神秘学 · 命相卜',
                  count: kSystems
                      .where((e) => e.tradition == MjTradition.west)
                      .length,
                  active: _tradition == MjTradition.west,
                  onTap: () => setState(() {
                    _tradition = MjTradition.west;
                    _pillar = null;
                  }),
                ),
              ),
            ],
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
          for (var i = 0; i < list.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: MjGrid.s2),
              child: _CatRow(
                item: list[i],
                index: i,
                enterable: _enterable(list[i]),
                onTap: () => _open(list[i]),
              ),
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
                color: MjColors.textMuted),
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
        child: Text(label,
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                color: on ? MjColors.goldBright : MjColors.textSecondary)),
      ),
    );
  }
}

// ── 传统卡片 ──

class _TraditionCard extends StatelessWidget {
  const _TraditionCard({
    required this.mark,
    required this.name,
    required this.en,
    required this.note,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String mark;
  final String name;
  final String en;
  final String note;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(MjGrid.s3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active
                ? MjColors.goldLine.withValues(alpha: 0.6)
                : MjColors.goldLine.withValues(alpha: 0.18),
          ),
          color: active
              ? MjColors.goldBright.withValues(alpha: 0.08)
              : MjColors.goldBright.withValues(alpha: 0.02),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.45)),
              ),
              child: Text(mark,
                  style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: MjColors.goldBright)),
            ),
            const SizedBox(width: MjGrid.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 16,
                          color: active
                              ? MjColors.goldBright
                              : MjColors.textPrimary)),
                  Text(en,
                      style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 8.5,
                          letterSpacing: 1.2,
                          color: MjColors.textMuted)),
                  const SizedBox(height: 2),
                  Text(note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 9.5,
                          color: MjColors.textMuted)),
                ],
              ),
            ),
            Text(
              count.toString().padLeft(2, '0'),
              style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 16,
                  color: active ? MjColors.goldBright : MjColors.textSecondary,
                  fontFeatures: MjFont.tabularNums),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 目录行 ──

class _CatRow extends StatelessWidget {
  const _CatRow({
    required this.item,
    required this.index,
    required this.enterable,
    required this.onTap,
  });

  final MjSystemEntry item;
  final int index;
  final bool enterable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final live = item.status == MjSystemStatus.live;
    return Opacity(
      opacity: live ? 1 : 0.72,
      child: MjPaperCard(
        padding: const EdgeInsets.symmetric(
            horizontal: MjGrid.s4, vertical: MjGrid.s3),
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
                    fontFeatures: MjFont.tabularNums),
              ),
            ),
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border:
                    Border.all(color: MjColors.goldLine.withValues(alpha: 0.4)),
              ),
              child: Text(
                item.name.characters.first,
                style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 13,
                    color: MjColors.goldLine),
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
                      Text(item.name,
                          style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 15,
                              color: MjColors.textPrimary)),
                      const SizedBox(width: MjGrid.s2),
                      Text(item.group,
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10,
                              color: MjColors.textMuted)),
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
                        color: MjColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  statusLabel(item.status),
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: live ? MjColors.goldBright : MjColors.textMuted),
                ),
                if (enterable) ...[
                  const SizedBox(height: 2),
                  Text('进入 →',
                      style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10,
                          color: MjColors.textMuted)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
