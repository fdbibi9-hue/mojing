/// 盘面基础件 —— 与紫微 `ChartBoard` 同一套视觉语言。
///
/// 为什么单独抽一层：紫微盘面是全 App 打磨最久的一块，用户明确要求
/// 「所有排盘的界面都和紫微斗数对齐」。对齐不是把每门都画成十二宫，
/// 而是统一这三件事：
///
///   1. **外框**：墨金细线方格，圆角 14，格与格之间 1px 细线；
///      外框用极淡的墨金渐变 + 轻投影 + 内描边，盘面有「装裱感」。
///   2. **标题**：等宽 9px / 字距 4 的眉标 + 宋体金字盘名 + 菱形细线分隔。
///   3. **宫格**：眉标 10.5 muted / 主文 13 / 强调金色 / 副文 10。
///
/// 页面只组装这些件，不再各写各的卡片。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';

Color get _hair => MjColors.goldLine.withValues(alpha: 0.24);

/// 盘面标题：眉标（等宽小字）+ 盘名（宋体金字）+ 菱形分隔 + 可选副题。
class MjBoardTitle extends StatelessWidget {
  const MjBoardTitle({
    super.key,
    required this.caption,
    required this.title,
    this.subtitle,
  });

  /// 眉标：方法名 · 时间
  final String caption;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          caption,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: MjFont.mono,
            fontSize: 9.5,
            letterSpacing: 4.2,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          textAlign: TextAlign.center,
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
        const _BoardDivider(),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 7),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              height: 1.6,
              letterSpacing: 0.4,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

/// 标题下的菱形细线分隔：中间一个小金菱，两侧渐隐细线。
class _BoardDivider extends StatelessWidget {
  const _BoardDivider();

  @override
  Widget build(BuildContext context) {
    final line = MjColors.goldLine.withValues(alpha: 0.42);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 34,
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [line.withValues(alpha: 0), line],
            ),
          ),
        ),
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
        Container(
          width: 34,
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [line, line.withValues(alpha: 0)],
            ),
          ),
        ),
      ],
    );
  }
}

/// 盘面外框：细线方格容器，墨金渐变底 + 轻投影 + 内描边。
class MjBoard extends StatelessWidget {
  const MjBoard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(SizedBox(height: 1, child: ColoredBox(color: _hair)));
      rows.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              MjColors.goldLine.withValues(alpha: 0.055),
              MjColors.inkBase,
            ),
            MjColors.inkBase,
            Color.alphaBlend(
              MjColors.textMuted.withValues(alpha: 0.025),
              MjColors.inkBase,
            ),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.30),
        ),
        boxShadow: [
          BoxShadow(
            color: MjColors.shadowWarm.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: MjColors.goldBright.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      ),
    );
  }
}

/// 盘面里的一个区块：整行标题格 + 内容。
class MjBoardBlock extends StatelessWidget {
  const MjBoardBlock({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hasTitle = title != null && title!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasTitle)
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  MjColors.goldLine.withValues(alpha: 0.07),
                  MjColors.goldLine.withValues(alpha: 0.02),
                ],
              ),
            ),
            padding: const EdgeInsets.fromLTRB(11, 8, 11, 7),
            child: Row(
              children: [
                RotatedBox(
                  quarterTurns: 1,
                  child: Container(
                    width: 4.5,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: MjColors.goldLine.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(0.8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title!,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 11.5,
                      letterSpacing: 1.6,
                      color: MjColors.goldLine,
                    ),
                  ),
                ),
                Container(
                  width: 18,
                  height: 1,
                  color: MjColors.goldLine.withValues(alpha: 0.28),
                ),
              ],
            ),
          ),
        if (hasTitle) SizedBox(height: 1, child: ColoredBox(color: _hair)),
        child,
      ],
    );
  }
}

/// 宫格数据
class MjBoardCellData {
  const MjBoardCellData({
    this.head = '',
    required this.main,
    this.sub,
    this.accent = false,
  });

  final String head;
  final String main;
  final String? sub;
  final bool accent;
}

/// 宫格区：等宽格，格间 1px 细线（与紫微宫位格同构）。
class MjBoardCells extends StatelessWidget {
  const MjBoardCells({
    super.key,
    required this.cols,
    required this.cells,
    this.minCellHeight = 52,
  });

  final int cols;
  final List<MjBoardCellData> cells;
  final double minCellHeight;

  @override
  Widget build(BuildContext context) {
    final n = cols < 1 ? 1 : cols;
    final rows = <Widget>[];
    for (var start = 0; start < cells.length; start += n) {
      final slice = cells.skip(start).take(n).toList();
      if (rows.isNotEmpty) {
        rows.add(SizedBox(height: 1, child: ColoredBox(color: _hair)));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < n; i++) ...[
                if (i > 0) SizedBox(width: 1, child: ColoredBox(color: _hair)),
                Expanded(
                  child: i < slice.length
                      ? _Cell(data: slice[i], minHeight: minCellHeight)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.data, required this.minHeight});

  final MjBoardCellData data;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: data.accent
          ? BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  MjColors.goldBright.withValues(alpha: 0.14),
                  MjColors.goldLine.withValues(alpha: 0.06),
                ],
              ),
            )
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (data.head.isNotEmpty)
            Text(
              data.head,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5,
                height: 1.4,
                letterSpacing: 0.5,
                color: MjColors.textMuted,
              ),
            ),
          if (data.head.isNotEmpty) const SizedBox(height: 3),
          Text(
            data.main,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: data.accent ? MjFont.serif : MjFont.sans,
              fontSize: data.accent ? 13.5 : 13,
              fontWeight: data.accent ? FontWeight.w600 : FontWeight.w500,
              height: 1.45,
              color: data.accent ? MjColors.goldBright : MjColors.textPrimary,
            ),
          ),
          if (data.sub != null && data.sub!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              data.sub!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10,
                height: 1.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 盘面表格：表头一行 + 数据行，行间 1px 细线；列数 ≥6 时横向滚动。
class MjBoardTable extends StatelessWidget {
  const MjBoardTable({
    super.key,
    required this.head,
    required this.rows,
  });

  final List<String> head;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final wide = head.length >= 6;
    Widget line(List<String> cells, {required bool isHead, int index = 0}) {
      return Row(
        children: [
          for (var i = 0; i < head.length; i++) ...[
            if (i > 0) SizedBox(width: 1, child: ColoredBox(color: _hair)),
            Expanded(
              child: Container(
                color: isHead
                    ? MjColors.goldLine.withValues(alpha: 0.08)
                    : (index.isOdd
                        ? MjColors.textMuted.withValues(alpha: 0.035)
                        : Colors.transparent),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                child: Text(
                  i < cells.length ? cells[i] : '—',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: isHead ? 10.5 : 12,
                    fontWeight: isHead ? FontWeight.w500 : FontWeight.w400,
                    letterSpacing: isHead ? 0.6 : 0,
                    height: 1.45,
                    color: isHead ? MjColors.textMuted : MjColors.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    final table = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        line(head, isHead: true),
        for (var ri = 0; ri < rows.length; ri++) ...[
          SizedBox(height: 1, child: ColoredBox(color: _hair)),
          line(rows[ri], isHead: false, index: ri),
        ],
      ],
    );

    if (!wide) return table;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 560),
        child: SizedBox(width: 560, child: table),
      ),
    );
  }
}

/// 药丸标签行（神煞、宜忌）
class MjBoardChips extends StatelessWidget {
  const MjBoardChips({super.key, required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final it in items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: MjColors.goldBright.withValues(alpha: 0.04),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.30),
                ),
              ),
              child: Text(
                it,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  color: MjColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 整段文字（口径、说明）
class MjBoardText extends StatelessWidget {
  const MjBoardText({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            Text(
              lines[i],
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                height: 1.92,
                color: MjColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}