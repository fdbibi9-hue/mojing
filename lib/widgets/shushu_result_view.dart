/// 术数盘面视图 —— 所有术数共用的盘面，视觉语言对齐紫微 `ChartBoard`。
///
/// 为什么要有这一层：网页端所有术数（六爻、梅花、奇门、六壬、太乙、黄历、
/// 玄空、八宅、灵签、塔罗……）共用一个**区块渲染器**，盘面永远是
/// 「一张卡 + 若干区块」。之前 App 里每门各写一套卡片，字号、间距、层级
/// 都不统一，看着散。这里把网页那六种区块原样搬过来：
///
///   kv     两列小格（标签在上、值在下）
///   grid   等宽格（奇门九宫、玄空飞星、牌阵）
///   table  表格（六爻装卦、四柱、择日扫描）
///   chips  药丸标签（神煞、宜忌）
///   lines  成段短句（动爻、口诀）
///   text   整段文字（口径说明）
///
/// 尺度全部照搬网页：区块间距 16、区块标题 12/字距 .08、kv 键 10.5 值 12.5、
/// grid 主字 14、表格 12、成段文字 12.5/行高 1.9。只把配色换回墨金。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/local_conclusion.dart';
import '../engine/shushu/guides.dart';
import '../engine/shushu/models.dart';
import 'local_conclusion_card.dart';
import 'pan_board.dart';

// ---------------------------------------------------------------------------
// 区块模型（对应网页 lib/shushu/core.ts 的 Block 联合类型）
// ---------------------------------------------------------------------------

sealed class ShushuBlock {
  const ShushuBlock({this.title});

  final String? title;
}

/// 两列键值
class KvBlock extends ShushuBlock {
  const KvBlock({super.title, required this.items});

  final List<(String, String)> items;
}

/// 等宽格
class GridBlock extends ShushuBlock {
  const GridBlock({super.title, this.cols = 3, required this.cells});

  final int cols;
  final List<GridCell> cells;
}

class GridCell {
  const GridCell({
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

/// 表格
class TableBlock extends ShushuBlock {
  const TableBlock({super.title, required this.head, required this.rows});

  final List<String> head;
  final List<List<String>> rows;
}

/// 药丸标签
class ChipsBlock extends ShushuBlock {
  const ChipsBlock({super.title, required this.items});

  final List<String> items;
}

/// 成段短句
class LinesBlock extends ShushuBlock {
  const LinesBlock({super.title, required this.lines});

  final List<String> lines;
}

/// 整段文字
class TextBlock extends ShushuBlock {
  const TextBlock({super.title, required this.text});

  final String text;
}

// ---------------------------------------------------------------------------
// ShushuResult -> 区块
// ---------------------------------------------------------------------------

/// 把结构化结果摊成网页那六种区块。
///
/// 顺序对应网页各门的惯用顺序：盘面图形 → 装卦/布宫表 → 数据块 → 口径。
List<ShushuBlock> blocksOf(ShushuResult r) {
  final out = <ShushuBlock>[];

  // 六爻：网页是一张装卦表（爻位/阴阳/纳甲/六亲/六神/世应/空亡）。
  // 本端没有世应、空亡两个字段，就不硬凑列，缺的列不出现。
  if (r.lines.isNotEmpty) {
    final rows = <List<String>>[];
    for (final l in r.lines.reversed) {
      rows.add([
        _yaoPosition(l.position),
        l.yang ? (l.moving ? '阳 · 动' : '阳') : (l.moving ? '阴 · 动' : '阴'),
        l.ganZhi ?? '—',
        l.relation ?? '—',
        l.beast ?? '—',
      ]);
    }
    out.add(TableBlock(
      title: '装卦（上 → 初）',
      head: const ['爻位', '阴阳', '纳甲', '六亲', '六神'],
      rows: rows,
    ));
  }

  // 九宫格：'1宫\n天蓬 · 休门' 这种两行文本，首行当宫位标签。
  if (r.grid.length == 9) {
    out.add(GridBlock(
      title: '九宫布局',
      cols: 3,
      cells: [
        for (final raw in r.grid) _gridCellOf(raw),
      ],
    ));
  }

  if (r.cards.isNotEmpty) {
    out.add(GridBlock(
      title: '牌阵',
      cols: 3,
      cells: [
        for (final c in r.cards)
          GridCell(
            head: c.position,
            main: c.reversed ? '${c.name}（逆）' : c.name,
            sub: c.keywords.isEmpty ? null : c.keywords.join(' · '),
          ),
      ],
    ));
  }

  for (final s in r.sections) {
    // 没有键值行的区块只出口径文字，否则同一标题会出现两次
    if (s.rows.isNotEmpty) {
      out.add(KvBlock(
        title: s.title,
        items: [for (final row in s.rows) (row.label, row.value)],
      ));
    }
    if (s.note != null && s.note!.trim().isNotEmpty) {
      out.add(TextBlock(title: s.title, text: s.note!));
    }
  }

  final hasGuide = r.sections.any((s) => s.title == kGuideTitle);
  if (!hasGuide) {
    final g = shushuHowToGuide(r.kind);
    if (g != null && g.trim().isNotEmpty) {
      out.add(TextBlock(title: kGuideTitle, text: g));
    }
  }

  if (r.disclaimer != null && r.disclaimer!.trim().isNotEmpty) {
    out.add(TextBlock(title: '口径与免责', text: r.disclaimer!));
  }

  return out;
}

String _yaoPosition(int p) => switch (p) {
      1 => '初爻',
      2 => '二爻',
      3 => '三爻',
      4 => '四爻',
      5 => '五爻',
      6 => '上爻',
      _ => '$p爻',
    };

GridCell _gridCellOf(String raw) {
  final parts = raw
      .split('\n')
      .map((x) => x.trim())
      .where((x) => x.isNotEmpty)
      .toList();
  if (parts.isEmpty) return const GridCell(main: '—');
  if (parts.length == 1) return GridCell(main: parts.first);
  return GridCell(
    head: parts.first,
    main: parts[1],
    sub: parts.length > 2 ? parts.sublist(2).join(' · ') : null,
  );
}

// ---------------------------------------------------------------------------
// 渲染器：盘面 = 标题（眉标 / 盘名 / 副题）+ 细线方格
// ---------------------------------------------------------------------------

/// 盘面：与紫微命盘同构——居中标题 + 墨金细线方格，格间 1px 细线。
class ShushuResultView extends StatelessWidget {
  const ShushuResultView({
    super.key,
    required this.result,
    required this.datetime,
    this.methodLabel,
  });

  final ShushuResult result;

  /// 起课时刻，`YYYY-MM-DDTHH:mm`，展示时把 T 换成空格
  final String datetime;
  final String? methodLabel;

  @override
  Widget build(BuildContext context) {
    final stamp = datetime.replaceFirst('T', ' ');
    final caption = [
      if (methodLabel != null && methodLabel!.isNotEmpty) methodLabel!,
      if (stamp.isNotEmpty) stamp,
    ].join(' · ');

    final conclusion = concludeShushu(result);
    final blocks = blocksOf(result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocalConclusionCard(conclusion: conclusion),
        const SizedBox(height: MjGrid.s4),
        MjBoardTitle(
          caption: caption,
          title: result.headline,
          subtitle: result.subtitle,
        ),
        const SizedBox(height: MjGrid.s4),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('shushu-detail-expand'),
            initiallyExpanded: true,
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: MjGrid.s2),
            title: Text(
              '详细盘面（可收起）',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MjColors.textSecondary,
              ),
            ),
            children: [
              MjBoard(
                children: [for (final b in blocks) _BlockView(block: b)],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BlockView extends StatelessWidget {
  const _BlockView({required this.block});

  final ShushuBlock block;

  @override
  Widget build(BuildContext context) {
    final b = block;
    return MjBoardBlock(
      title: b.title,
      child: switch (b) {
        KvBlock b => _kv(b),
        GridBlock b => _grid(context, b),
        TableBlock b => MjBoardTable(head: b.head, rows: b.rows),
        ChipsBlock b => MjBoardChips(items: b.items),
        LinesBlock b => MjBoardText(lines: b.lines),
        TextBlock b => MjBoardText(lines: [b.text]),
      },
    );
  }

  /// 键值：窄屏两列、宽屏四列，格间细线
  Widget _kv(KvBlock b) => LayoutBuilder(
        builder: (context, c) => MjBoardCells(
          cols: c.maxWidth >= 520 ? 4 : 2,
          cells: [
            for (final it in b.items) MjBoardCellData(head: it.$1, main: it.$2),
          ],
        ),
      );

  /// 九宫 / 牌阵：手机上最多 3 列，宽屏最多 5 列
  Widget _grid(BuildContext context, GridBlock b) {
    final wide = MediaQuery.sizeOf(context).width >= 520;
    final want = b.cols < 1 ? 1 : b.cols;
    final cols = wide ? (want > 5 ? 5 : want) : (want > 3 ? 3 : want);
    return MjBoardCells(
      cols: cols,
      minCellHeight: 64,
      cells: [
        for (final c in b.cells)
          MjBoardCellData(
            head: c.head,
            main: c.main,
            sub: c.sub,
            accent: c.accent,
          ),
      ],
    );
  }
}
