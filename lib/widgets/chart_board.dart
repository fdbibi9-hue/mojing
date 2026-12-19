/// 紫微命盘盘面 —— 与网页端 `components/ChartBoard.tsx` + `PalaceCell.tsx` 1:1 对齐。
///
/// 盘面刻意是传统十二宫方格（4×4 外圈 + 中央摘要），不是圆盘。
///
/// 布局（地支绝对方位）：
/// ```
/// 巳 午 未 申
/// 辰 [ 中央 ] 酉
/// 卯 [ 摘要 ] 戌
/// 寅 丑 子 亥
/// ```
///
/// 功能对齐网页端：
///   - 本命 / 大限 / 流年 三视角切换，流年可逐年翻；切换后叠加该干四化
///   - 每宫列出主星（含亮度、生年四化、叠加四化）、吉星、压力星曜、杂曜
///   - 点宫位 → 高亮并画出三方四正（本宫 / 对宫 / 两个三合宫）
///   - 点四化角标 → 下方展开四化详情（释义 / 三方四正 / 宫干自化 / 飞化路径）
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/iztro/constants.dart'
    show kEarthlyBranches, kHeavenlyStems;
import '../engine/iztro/mutagen.dart' show mutagenOfStem;
import '../engine/types.dart';
import 'liquid_glass.dart';
import 'surface.dart' show MjHairLine;

/// 时间视角。
enum ChartTimeView { mingpan, daxian, liunian }

/// 四化释义（静态知识，非 AI 生成）。
const Map<String, String> _huaMeaning = {
  '禄': '主收获、机会与资源，凡事增益、易结善缘。',
  '权': '主掌控、扩张与竞争，凡事由我主导，宜以专技立身。',
  '科': '主名声、文书与贵人，凡事显达、有条理。',
  '忌': '主执着、阻碍与消耗，为课题所在，宜收敛面对、谨慎行事。',
};

/// 宫干自化释义。
const Map<String, String> _selfMeaning = {
  '禄': '自化禄属「外漏」：机会易得亦易散，财来财去、易结缘却难久守，宜主动落袋为安。',
  '权': '自化权属「自专」：自主意识强、外露强势，但自我加码、缺乏节制，易流于独断。',
  '科': '自化科属「外显」：处事随和、名声文书外扬，为自化中最温和者，瑕不掩瑜。',
  '忌': '自化忌属「忌出」：自我消耗、执着于内，易在不自知中损耗，力量消散于本宫；凡事宜主动放下、勿钻牛角尖。',
};

/// 点中的四化角标。
class _SiHuaSel {
  const _SiHuaSel({
    required this.starName,
    required this.hua,
    required this.branch,
    required this.overlay,
  });

  final String starName;
  final String hua;
  final int branch;
  final bool overlay;
}

class ChartBoard extends StatefulWidget {
  const ChartBoard({
    super.key,
    required this.chart,
    this.onPalaceTap,
  });

  final ZiweiChart chart;

  /// 长按宫位时回调（用于打开宫位明细）。
  final ValueChanged<Palace>? onPalaceTap;

  @override
  State<ChartBoard> createState() => _ChartBoardState();
}

class _ChartBoardState extends State<ChartBoard> {
  ChartTimeView _view = ChartTimeView.mingpan;
  int _year = DateTime.now().year;
  int? _selected;
  _SiHuaSel? _sihua;


  @override
  void didUpdateWidget(covariant ChartBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldB = oldWidget.chart.birthInfo;
    final b = widget.chart.birthInfo;
    if (oldB.year != b.year ||
        oldB.month != b.month ||
        oldB.day != b.day ||
        oldB.hour != b.hour ||
        oldB.gender != b.gender) {
      _selected = null;
      _sihua = null;
    }
  }

  int get _yearStemIndex => ((_year - 4) % 10 + 10) % 10;

  DaXian? get _currentDx {
    final i = widget.chart.currentDaXianIndex;
    if (i < 0 || i >= widget.chart.daXians.length) return null;
    return widget.chart.daXians[i];
  }

  Map<String, SiHua> get _overlay {
    if (_view == ChartTimeView.daxian) {
      final dx = _currentDx;
      return dx == null ? const {} : mutagenOfStem(dx.stem);
    }
    if (_view == ChartTimeView.liunian) {
      return mutagenOfStem(_yearStemIndex);
    }
    return const {};
  }

  String? get _overlayLabel => switch (_view) {
        ChartTimeView.daxian => '限',
        ChartTimeView.liunian => '年',
        ChartTimeView.mingpan => null,
      };

  void _select(int branch) {
    setState(() {
      _selected = _selected == branch ? null : branch;
      _sihua = null;
    });
  }

  void _toggleSiHua(_SiHuaSel sel) {
    setState(() {
      final old = _sihua;
      final same = old != null &&
          old.branch == sel.branch &&
          old.starName == sel.starName &&
          old.hua == sel.hua &&
          old.overlay == sel.overlay;
      _sihua = same ? null : sel;
    });
  }

  void _switchView(ChartTimeView view) {
    if (_view == view) return;
    setState(() {
      _view = view;
      _sihua = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final chart = widget.chart;
    final byBranch = <int, Palace>{
      for (final p in chart.palaces) p.branch: p,
    };
    final sanFang = _selected == null
        ? const <int>[]
        : _sanFangSiZheng(_selected!);

    return MjGlassPanel(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      radius: 24,
      tinted: true,
      tint: MjColors.glowGold,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TimeNav(
          view: _view,
          year: _year,
          currentDx: _currentDx,
          overlayStem:
              _view == ChartTimeView.daxian
                  ? (_currentDx?.stem ?? 0)
                  : _yearStemIndex,
          onView: _switchView,
          onYear: (y) => setState(() {
            _year = y;
            _sihua = null;
            _view = ChartTimeView.liunian;
          }),
          palaces: chart.palaces,
        ),
        const SizedBox(height: MjGrid.s3),

        // 命盘标题
        Column(
          children: [
            Text(
              'ZI WEI DOU SHU',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 9.5,
                letterSpacing: 4.2,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '紫微斗数命盘',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 17,
                fontWeight: FontWeight.w500,
                letterSpacing: 5,
                color: MjColors.goldBright,
                shadows: [
                  Shadow(
                    color: MjColors.goldLine.withValues(alpha: 0.28),
                    blurRadius: 14,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _titleLine(reverse: false),
                const SizedBox(width: 7),
                RotatedBox(
                  quarterTurns: 1,
                  child: Container(
                    width: 4.5,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: MjColors.goldLine.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(0.8),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                _titleLine(reverse: true),
              ],
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s3),

        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 1.0;
            // 物理像素对齐：88.75 这类宽度在 3x 屏上会各自进位，
            // 四格相加比容器宽 2px（黄黑条）。先落到物理像素网格再取整。
            final dpr = MediaQuery.of(context).devicePixelRatio;
            // 外层 Container 有 1px 边框，可用宽要扣掉 2px，否则四格刚好超 1.7px
            final rawW = (constraints.maxWidth - 2 - gap * 3) / 4;
            final cellW = ((rawW * dpr).floorToDouble()) / dpr;
            final cellH = cellW * 1.62;

            Widget cell(int branch) {
              final p = byBranch[branch];
              if (p == null) return SizedBox(width: cellW, height: cellH);
              return SizedBox(
                width: cellW,
                height: cellH,
                child: _PalaceCell(
                  palace: p,
                  cellWidth: cellW,
                  selected: _selected == branch,
                  sanFang: sanFang.contains(branch) && _selected != branch,
                  overlay: _overlay,
                  overlayLabel: _overlayLabel,
                  onTap: () => _select(branch),
                  onLongPress:
                      widget.onPalaceTap == null ? null : () => widget.onPalaceTap!(p),
                  onSiHua: _toggleSiHua,
                ),
              );
            }

            Widget hLine() => Container(
                  height: gap,
                  color: MjColors.goldLine.withValues(alpha: 0.24),
                );

            return Container(
              decoration: BoxDecoration(
                color: MjColors.inkBase.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.30),
                ),
                boxShadow: [
                  BoxShadow(
                    color: MjColors.shadowWarm.withValues(alpha: 0.24),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          cell(5),
                          const SizedBox(width: gap),
                          cell(6),
                          const SizedBox(width: gap),
                          cell(7),
                          const SizedBox(width: gap),
                          cell(8),
                        ],
                      ),
                      hLine(),
                      Row(
                        children: [
                          cell(4),
                          const SizedBox(width: gap),
                          SizedBox(width: cellW * 2 + gap, height: cellH),
                          const SizedBox(width: gap),
                          cell(9),
                        ],
                      ),
                      hLine(),
                      Row(
                        children: [
                          cell(3),
                          const SizedBox(width: gap),
                          SizedBox(width: cellW * 2 + gap, height: cellH),
                          const SizedBox(width: gap),
                          cell(10),
                        ],
                      ),
                      hLine(),
                      Row(
                        children: [
                          cell(2),
                          const SizedBox(width: gap),
                          cell(1),
                          const SizedBox(width: gap),
                          cell(0),
                          const SizedBox(width: gap),
                          cell(11),
                        ],
                      ),
                    ],
                  ),
                  // 中央摘要：占 2×2
                  Positioned(
                    left: cellW + gap,
                    top: cellH + gap,
                    width: cellW * 2 + gap,
                    height: cellH * 2 + gap,
                    child: _CenterSummary(
                      chart: chart,
                      currentDx: _currentDx,
                    ),
                  ),
                  // 三方四正连线
                  if (_selected != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _SanFangPainter(branches: sanFang),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),

        const SizedBox(height: MjGrid.s2),
        _Legend(onHint: () => _showHint(context)),

        if (_sihua != null) ...[
          const SizedBox(height: MjGrid.s3),
          _SiHuaPanel(
            chart: chart,
            selection: _sihua!,
            view: _view,
            year: _year,
            overlay: _overlay,
            overlayLabel: _overlayLabel,
            onClose: () => setState(() => _sihua = null),
          ),
        ],
      ],
      ),
    );
  }

  Widget _titleLine({required bool reverse}) {
    final line = MjColors.goldLine.withValues(alpha: 0.42);
    return Container(
      width: 34,
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: reverse
              ? [line, line.withValues(alpha: 0)]
              : [line.withValues(alpha: 0), line],
        ),
      ),
    );
  }

  void _showHint(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          '点宫位看三方四正 · 点四化角标看落宫路径 · 长按宫位看星曜明细',
          style: TextStyle(fontFamily: MjFont.sans, fontSize: 12),
        ),
        duration: Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static List<int> _sanFangSiZheng(int branch) => [
        branch,
        (branch + 6) % 12,
        (branch + 4) % 12,
        (branch + 8) % 12,
      ];

}

// ===========================================================================
// 时间导航
// ===========================================================================

class _TimeNav extends StatelessWidget {
  const _TimeNav({
    required this.view,
    required this.year,
    required this.currentDx,
    required this.overlayStem,
    required this.onView,
    required this.onYear,
    required this.palaces,
  });

  final ChartTimeView view;
  final int year;
  final DaXian? currentDx;
  final int overlayStem;
  final ValueChanged<ChartTimeView> onView;
  final ValueChanged<int> onYear;
  final List<Palace> palaces;

  @override
  Widget build(BuildContext context) {
    final overlay = mutagenOfStem(overlayStem);
    final items = <String, SiHua>{
      for (final e in overlay.entries) e.key: e.value,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: MjColors.inkBase.withValues(alpha: 0.34),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _Tab(
                  label: '本命',
                  active: view == ChartTimeView.mingpan,
                  onTap: () => onView(ChartTimeView.mingpan),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: _Tab(
                  label: currentDx == null
                      ? '大限'
                      : '大限 ${currentDx!.startAge}–${currentDx!.endAge}',
                  active: view == ChartTimeView.daxian,
                  onTap: () => onView(ChartTimeView.daxian),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                flex: 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: view == ChartTimeView.liunian
                        ? MjColors.goldLine.withValues(alpha: 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: view == ChartTimeView.liunian
                          ? MjColors.goldLine.withValues(alpha: 0.25)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => onView(ChartTimeView.liunian),
                          behavior: HitTestBehavior.opaque,
                          child: Text(
                            '流年',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              color: view == ChartTimeView.liunian
                                  ? MjColors.goldBright
                                  : MjColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                      _YearButton(label: '‹', onTap: () => onYear(year - 1)),
                      GestureDetector(
                        onTap: () => onView(ChartTimeView.liunian),
                        child: Text(
                          '$year',
                          style: TextStyle(
                            fontFamily: MjFont.mono,
                            fontSize: 11.5,
                            color: view == ChartTimeView.liunian
                                ? MjColors.goldBright
                                : MjColors.textMuted,
                          ),
                        ),
                      ),
                      _YearButton(label: '›', onTap: () => onYear(year + 1)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (view != ChartTimeView.mingpan) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                view == ChartTimeView.daxian
                    ? '大限·${kHeavenlyStems[overlayStem]}干四化：'
                    : '$year·${kHeavenlyStems[overlayStem]}年四化：',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: MjColors.textMuted,
                ),
              ),
              for (final hua in ['禄', '权', '科', '忌'])
                if (_starOf(items, hua) != null)
                  Text(
                    '${_starOf(items, hua)}化$hua',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _huaColor(hua),
                    ),
                  ),
            ],
          ),
        ],
      ],
    );
  }

  static String? _starOf(Map<String, SiHua> map, String label) {
    for (final e in map.entries) {
      if (e.value.label == label) return e.key;
    }
    return null;
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? MjColors.goldLine.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active
                ? MjColors.goldLine.withValues(alpha: 0.25)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11.5,
            color: active ? MjColors.goldBright : MjColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _YearButton extends StatelessWidget {
  const _YearButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 16,
          height: 18,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ),
      );
}

// ===========================================================================
// 单宫
// ===========================================================================

Color _huaColor(String hua) => switch (hua) {
      '禄' => MjColors.jade,
      '权' => MjColors.goldBright,
      '科' => MjColors.textSecondary,
      _ => MjColors.error,
    };

class _PalaceCell extends StatelessWidget {
  const _PalaceCell({
    required this.palace,
    required this.cellWidth,
    required this.selected,
    required this.sanFang,
    required this.overlay,
    required this.overlayLabel,
    required this.onTap,
    required this.onLongPress,
    required this.onSiHua,
  });

  final Palace palace;
  final double cellWidth;
  final bool selected;
  final bool sanFang;
  final Map<String, SiHua> overlay;
  final String? overlayLabel;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<_SiHuaSel> onSiHua;

  @override
  Widget build(BuildContext context) {
    final majors = palace.stars.where((s) => s.type == 'major').toList();
    final lucky = palace.stars.where((s) => s.type == 'lucky').toList();
    final sha = palace.stars.where((s) => s.type == 'sha').toList();
    final minor = palace.stars
        .where((s) => s.type != 'major' && s.type != 'lucky' && s.type != 'sha')
        .toList();

    final bg = selected
        ? MjColors.goldLine.withValues(alpha: 0.22)
        : sanFang
            ? MjColors.goldLine.withValues(alpha: 0.11)
            : palace.isCurrentDaXian
                ? (MjColors.isLight ? MjColors.goldLine.withValues(alpha: 0.26) : const Color(0x55241A08))
                : palace.isMingGong
                    ? MjColors.goldLine.withValues(alpha: 0.08)
                    : MjColors.inkBase.withValues(alpha: 0.30);

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          border: selected
              ? Border.all(color: MjColors.goldBright, width: 1.4)
              : sanFang
                  ? Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.4),
                    )
                  : null,
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: cellWidth - 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 宫名 + 命 / 身
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              palace.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.3,
                                color: palace.isMingGong
                                    ? MjColors.goldBright
                                    : palace.isShenGong
                                        ? MjColors.jade
                                        : MjColors.textSecondary,
                              ),
                            ),
                          ),
                          if (palace.isMingGong) _TinyTag('命', MjColors.goldBright),
                          if (palace.isShenGong) _TinyTag('身', MjColors.jade),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${kHeavenlyStems[palace.stem]}${kEarthlyBranches[palace.branch]}',
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 8.5,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),

                      // 主星
                      if (majors.isEmpty)
                        Text(
                          palace.borrowedStars?.isNotEmpty == true
                              ? '空宫 · 借${palace.borrowedFromName ?? ''}'
                              : '空宫',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10,
                            fontStyle: FontStyle.italic,
                            color: MjColors.textMuted.withValues(alpha: 0.8),
                          ),
                        )
                      else
                        for (final s in majors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 1),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  s.name,
                                  style: TextStyle(
                                    fontFamily: MjFont.sans,
                                    fontSize: 12.5,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                    color: s.brightness == 'bright'
                                        ? MjColors.goldBright
                                        : s.brightness == 'dim'
                                            ? (MjColors.isLight ? MjColors.amber : const Color(0xFF8A5F33))
                                            : MjColors.amber,
                                  ),
                                ),
                                if (s.siHua != null)
                                  _Badge(
                                    hua: s.siHua!.label,
                                    onTap: () => onSiHua(_SiHuaSel(
                                      starName: s.name,
                                      hua: s.siHua!.label,
                                      branch: palace.branch,
                                      overlay: false,
                                    )),
                                  ),
                                if (overlay[s.name] != null)
                                  _Badge(
                                    hua: overlay[s.name]!.label,
                                    label: overlayLabel,
                                    overlay: true,
                                    onTap: () => onSiHua(_SiHuaSel(
                                      starName: s.name,
                                      hua: overlay[s.name]!.label,
                                      branch: palace.branch,
                                      overlay: true,
                                    )),
                                  ),
                              ],
                            ),
                          ),

                      // 吉星
                      if (lucky.isNotEmpty)
                        Wrap(
                          spacing: 3,
                          children: [
                            for (final s in lucky)
                              _AuxStar(
                                star: s,
                                color: MjColors.jade,
                                branch: palace.branch,
                                overlay: overlay,
                                overlayLabel: overlayLabel,
                                onSiHua: onSiHua,
                              ),
                          ],
                        ),

                      // 压力星曜
                      if (sha.isNotEmpty)
                        Wrap(
                          spacing: 3,
                          children: [
                            for (final s in sha)
                              _AuxStar(
                                star: s,
                                color: MjColors.error.withValues(alpha: 0.72),
                                branch: palace.branch,
                                overlay: overlay,
                                overlayLabel: overlayLabel,
                                onSiHua: onSiHua,
                              ),
                          ],
                        ),

                      // 杂曜
                      if (minor.isNotEmpty)
                        Wrap(
                          spacing: 3,
                          children: [
                            for (final s in minor)
                              _AuxStar(
                                star: s,
                                color: MjColors.textMuted,
                                branch: palace.branch,
                                overlay: overlay,
                                overlayLabel: overlayLabel,
                                onSiHua: onSiHua,
                                showBrightness: true,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // 大限年龄（右上）
            if (palace.daXianAge != null)
              Positioned(
                right: 3,
                top: 2,
                child: Text(
                  '${palace.daXianAge![0]}–${palace.daXianAge![1]}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 8.5,
                    color: palace.isCurrentDaXian
                        ? (MjColors.isLight ? MjColors.amber : const Color(0xFF8A5F33))
                        : MjColors.textMuted.withValues(alpha: 0.75),
                  ),
                ),
              ),

            // 当前大限：左侧竖条
            if (palace.isCurrentDaXian)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 2.5, color: MjColors.amber),
              ),
          ],
        ),
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  const _TinyTag(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 2),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        text,
        style: TextStyle(fontFamily: MjFont.sans, fontSize: 7, color: color),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.hua,
    required this.onTap,
    this.label,
    this.overlay = false,
  });

  final String hua;
  final String? label;
  final bool overlay;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _huaColor(hua);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(left: 1),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0.5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: color.withValues(alpha: overlay ? 0.55 : 0.4),
            width: overlay ? 0.8 : 1,
          ),
        ),
        child: Text(
          '${label ?? ''}$hua',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 7.5,
            height: 1.1,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _AuxStar extends StatelessWidget {
  const _AuxStar({
    required this.star,
    required this.color,
    required this.branch,
    required this.overlay,
    required this.overlayLabel,
    required this.onSiHua,
    this.showBrightness = false,
  });

  final Star star;
  final Color color;
  final int branch;
  final Map<String, SiHua> overlay;
  final String? overlayLabel;
  final ValueChanged<_SiHuaSel> onSiHua;
  final bool showBrightness;

  @override
  Widget build(BuildContext context) {
    final natal = star.siHua;
    final ov = overlay[star.name];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${star.name}'
          '${showBrightness && star.brightnessRaw != null ? '[${star.brightnessRaw!.label}]' : ''}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 8.5,
            height: 1.35,
            color: color,
          ),
        ),
        if (natal != null)
          _Badge(
            hua: natal.label,
            onTap: () => onSiHua(_SiHuaSel(
              starName: star.name,
              hua: natal.label,
              branch: branch,
              overlay: false,
            )),
          ),
        if (ov != null)
          _Badge(
            hua: ov.label,
            label: overlayLabel,
            overlay: true,
            onTap: () => onSiHua(_SiHuaSel(
              starName: star.name,
              hua: ov.label,
              branch: branch,
              overlay: true,
            )),
          ),
      ],
    );
  }
}

// ===========================================================================
// 中央摘要
// ===========================================================================

class _CenterSummary extends StatelessWidget {
  const _CenterSummary({required this.chart, required this.currentDx});

  final ZiweiChart chart;
  final DaXian? currentDx;

  @override
  Widget build(BuildContext context) {
    final lunar = chart.lunarInfo;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            MjColors.goldLine.withValues(alpha: 0.10),
            MjColors.inkBase.withValues(alpha: 0.55),
            MjColors.textMuted.withValues(alpha: 0.05),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.18),
          width: 0.8,
        ),
      ),
      padding: const EdgeInsets.all(8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '☯',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 46,
                height: 1,
                color: MjColors.goldLine.withValues(alpha: 0.14),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '紫微斗数',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10,
                letterSpacing: 3,
                color: MjColors.goldLine,
              ),
            ),
            const SizedBox(height: 4),
            _CenterRow('命宫', kEarthlyBranches[chart.mingGongBranch], MjColors.goldLine),
            _CenterRow('身宫', kEarthlyBranches[chart.shenGongBranch], MjColors.jade),
            const SizedBox(height: 2),
            Text(
              chart.wuxingJuName,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 11,
                letterSpacing: 0.5,
                color: MjColors.goldLine,
              ),
            ),
            if (currentDx != null) ...[
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: MjColors.amber.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: MjColors.amber.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      '当前大限',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 8,
                        letterSpacing: 1,
                        color: MjColors.amber,
                      ),
                    ),
                    Text(
                      '${currentDx!.startAge}–${currentDx!.endAge}岁',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 12,
                        color: MjColors.amber,
                      ),
                    ),
                    Text(
                      _palaceNameAt(currentDx!.branch),
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 9,
                        color: MjColors.amber.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 7),
            Text(
              '${lunar.lunarYear}·${lunar.isLeapMonth ? '闰' : ''}'
              '${lunar.lunarMonth}·${lunar.lunarDay}',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 8.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _palaceNameAt(int branch) {
    for (final p in chart.palaces) {
      if (p.branch == branch) return p.name;
    }
    return '—';
  }
}

class _CenterRow extends StatelessWidget {
  const _CenterRow(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 9.5,
            color: MjColors.textMuted,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 11.5,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// 三方四正连线
// ===========================================================================

class _SanFangPainter extends CustomPainter {
  const _SanFangPainter({required this.branches});

  final List<int> branches;

  /// 各宫中心（百分比）。
  static const Map<int, Offset> _pos = {
    5: Offset(0.125, 0.125),
    6: Offset(0.375, 0.125),
    7: Offset(0.625, 0.125),
    8: Offset(0.875, 0.125),
    4: Offset(0.125, 0.375),
    9: Offset(0.875, 0.375),
    3: Offset(0.125, 0.625),
    10: Offset(0.875, 0.625),
    2: Offset(0.125, 0.875),
    1: Offset(0.375, 0.875),
    0: Offset(0.625, 0.875),
    11: Offset(0.875, 0.875),
  };

  @override
  void paint(Canvas canvas, Size size) {
    if (branches.length < 4) return;
    Offset at(int b) {
      final p = _pos[b] ?? const Offset(0.5, 0.5);
      return Offset(p.dx * size.width, p.dy * size.height);
    }

    final p0 = at(branches[0]);
    final p1 = at(branches[1]);
    final p2 = at(branches[2]);
    final p3 = at(branches[3]);

    final paint = Paint()
      ..color = MjColors.goldLine.withValues(alpha: 0.62)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    _dashedLine(canvas, p0, p1, paint);
    _dashedLine(canvas, p0, p2, paint);
    _dashedLine(canvas, p2, p3, paint);
    _dashedLine(canvas, p3, p0, paint);

    final dot = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 4; i++) {
      final p = [p0, p1, p2, p3][i];
      dot.color = MjColors.goldBright.withValues(alpha: i == 0 ? 0.85 : 0.45);
      canvas.drawCircle(p, 2.6, dot);
    }
  }

  void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 6.0;
    const gap = 5.0;
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    var t = 0.0;
    while (t < total) {
      final end = math.min(t + dash, total);
      canvas.drawLine(a + dir * t, a + dir * end, paint);
      t = end + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SanFangPainter oldDelegate) =>
      oldDelegate.branches.join(',') != branches.join(',');
}

// ===========================================================================
// 图例
// ===========================================================================

class _Legend extends StatelessWidget {
  const _Legend({required this.onHint});

  final VoidCallback onHint;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final h in ['禄', '权', '科', '忌'])
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _huaColor(h).withValues(alpha: 0.4)),
            ),
            child: Text(
              '化$h',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: _huaColor(h),
              ),
            ),
          ),
        GestureDetector(
          onTap: onHint,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.2),
              ),
            ),
            child: Text(
              '点宫位看三方四正 · 点四化看落宫',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 9,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// 四化详情面板
// ===========================================================================

class _SiHuaPanel extends StatelessWidget {
  const _SiHuaPanel({
    required this.chart,
    required this.selection,
    required this.view,
    required this.year,
    required this.overlay,
    required this.overlayLabel,
    required this.onClose,
  });

  final ZiweiChart chart;
  final _SiHuaSel selection;
  final ChartTimeView view;
  final int year;
  final Map<String, SiHua> overlay;
  final String? overlayLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final byBranch = <int, Palace>{
      for (final p in chart.palaces) p.branch: p,
    };
    final self = byBranch[selection.branch];
    if (self == null) return const SizedBox.shrink();

    final sf = _ChartBoardState._sanFangSiZheng(selection.branch);
    final rows = <(Palace, String)>[];
    for (var i = 0; i < sf.length; i++) {
      final p = byBranch[sf[i]];
      if (p == null) continue;
      rows.add((p, i == 0 ? '本宫' : i == 1 ? '对宫' : '三合'));
    }

    final sourceLabel = selection.overlay
        ? (view == ChartTimeView.daxian ? '大限四化' : '流年四化')
        : '生年四化';
    final stemName = selection.overlay
        ? (view == ChartTimeView.daxian
            ? kHeavenlyStems[_dxStem(chart)]
            : kHeavenlyStems[((year - 4) % 10 + 10) % 10])
        : kHeavenlyStems[chart.lunarInfo.yearStem];

    final selfList = self.selfSihua ?? const <SelfSihuaMark>[];

    return Container(
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        color: MjColors.inkCard.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.24)),
        boxShadow: [
          BoxShadow(color: MjColors.shadowWarm, blurRadius: 16),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '化${selection.hua}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _huaColor(selection.hua),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                selection.starName,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '落【${self.name}】'
                  '${kHeavenlyStems[self.stem]}${kEarthlyBranches[self.branch]}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  '$sourceLabel${stemName.isEmpty ? '' : ' · $stemName干'}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 8.5,
                    color: MjColors.goldLine,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onClose,
                child: Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _huaMeaning[selection.hua] ?? '',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              height: 1.8,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 0.5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: MjColors.goldLine.withValues(alpha: 0.24),
                      ),
                    ),
                    child: Text(
                      row.$2,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 8.5,
                        color: row.$2 == '本宫'
                            ? MjColors.goldBright
                            : MjColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    row.$1.name,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      color: MjColors.goldLine,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${kHeavenlyStems[row.$1.stem]}${kEarthlyBranches[row.$1.branch]}'
                      ' · ${_starsText(row.$1)}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        height: 1.6,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 本宫自化
          if (selfList.isNotEmpty) ...[
            const SizedBox(height: 3),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(MjGrid.s2),
              decoration: BoxDecoration(
                color: MjColors.inkBase.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 5,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '本宫自化',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10.5,
                          color: MjColors.goldLine,
                        ),
                      ),
                      for (final s in selfList)
                        Text(
                          '${s.starName}自化${s.siHua.label}',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 9.5,
                            color: _huaColor(s.siHua.label),
                          ),
                        ),
                    ],
                  ),
                  for (final s in selfList)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        _selfMeaning[s.siHua.label] ?? '',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          height: 1.75,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],

          if (rows.length == 4) ...[
            const SizedBox(height: MjGrid.s2),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '飞化路径：化${selection.hua}入'),
                  TextSpan(
                    text: '【${rows[0].$1.name}】',
                    style: TextStyle(color: MjColors.goldLine),
                  ),
                  TextSpan(text: '，${selection.hua == '忌' ? '冲' : '照'}'),
                  TextSpan(
                    text: '【${rows[1].$1.name}】',
                    style: TextStyle(color: MjColors.goldLine),
                  ),
                  const TextSpan(text: '，三方会'),
                  TextSpan(
                    text: '【${rows[2].$1.name}】【${rows[3].$1.name}】',
                    style: TextStyle(color: MjColors.goldLine),
                  ),
                  const TextSpan(text: '，构成三方四正。'),
                  if (selection.hua == '忌')
                    TextSpan(
                      text: ' 化忌冲击力指向对宫，【${rows[1].$1.name}】所主事务易受扰动，宜先安内再图外。',
                    ),
                ],
              ),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.85,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 当前大限宫干（索引越界时退回年干）。
  static int _dxStem(ZiweiChart chart) {
    final i = chart.currentDaXianIndex;
    if (i < 0 || i >= chart.daXians.length) {
      return ((DateTime.now().year - 4) % 10 + 10) % 10;
    }
    return chart.daXians[i].stem;
  }

  String _starsText(Palace p) {    final majors = p.stars.where((s) => s.type == 'major').toList();
    if (majors.isEmpty) {
      final borrowed = p.borrowedStars;
      if (borrowed != null && borrowed.isNotEmpty) {
        return '空宫（借 ${p.borrowedFromName ?? ''}：${borrowed.join('、')}）';
      }
      return '空宫';
    }
    return majors.map((s) {
      final natal = s.siHua == null ? '' : '化${s.siHua!.label}';
      final ov = overlay[s.name];
      final ovTxt = ov == null ? '' : '[${overlayLabel ?? ''}化${ov.label}]';
      return '${s.name}$natal$ovTxt';
    }).join('、');
  }
}

// ===========================================================================
// 宫位明细（长按宫位时打开）
// ===========================================================================

/// 单宫星曜明细：主星 / 吉星 / 压力星曜 / 杂曜分行列出，附亮度、四化与宫干自化。
///
/// 盘面本身已经把星名全部铺开；这个弹层用于看清类型、亮度与空宫借星。
class PalaceDetailSheet extends StatelessWidget {
  const PalaceDetailSheet({super.key, required this.palace});

  final Palace palace;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (ctx, controller) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(
            MjGrid.s5,
            MjGrid.s4,
            MjGrid.s5,
            MjGrid.s8,
          ),
          children: [
            Row(
              children: [
                Text(
                  palace.name,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 21,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(width: MjGrid.s2),
                Text(
                  '${kHeavenlyStems[palace.stem]}${kEarthlyBranches[palace.branch]}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 11,
                    color: MjColors.textMuted,
                  ),
                ),
                const Spacer(),
                if (palace.daXianAge != null)
                  Text(
                    '大限 ${palace.daXianAge![0]}–${palace.daXianAge![1]}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.goldLine,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: MjGrid.s3),
            const MjHairLine(opacity: 0.14),
            const SizedBox(height: MjGrid.s3),
            if (palace.stars.isEmpty)
              Text(
                '本宫无星',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.textMuted,
                ),
              )
            else
              for (final s in palace.stars)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 66,
                        child: Text(
                          s.name,
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 14.5,
                            color: s.type == 'major'
                                ? MjColors.textPrimary
                                : MjColors.textSecondary,
                          ),
                        ),
                      ),
                      if (s.brightnessRaw != null)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: MjColors.goldLine.withValues(alpha: 0.24),
                            ),
                          ),
                          child: Text(
                            s.brightnessRaw!.label,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 9,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ),
                      if (s.siHua != null)
                        Text(
                          '化${s.siHua!.label}',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10,
                            color: _huaColor(s.siHua!.label),
                          ),
                        ),
                      const Spacer(),
                      Text(
                        _typeLabel(s.type),
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 9.5,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
            if (palace.selfSihua?.isNotEmpty == true) ...[
              const SizedBox(height: MjGrid.s3),
              Text(
                '宫干自化：'
                '${palace.selfSihua!.map((s) => '${s.starName}化${s.siHua.label}').join('、')}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  height: 1.7,
                  color: MjColors.amber,
                ),
              ),
            ],
            if (palace.isEmpty && palace.borrowedStars?.isNotEmpty == true) ...[
              const SizedBox(height: MjGrid.s2),
              Text(
                '空宫，借对宫（${palace.borrowedFromName ?? ''}）'
                '${palace.borrowedStars!.join('、')}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  height: 1.7,
                  color: MjColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _typeLabel(String type) => switch (type) {
        'major' => '主星',
        'lucky' => '有利因素',
        'sha' => '压力星曜',
        _ => '杂曜',
      };
}
