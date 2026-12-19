/// 卦象绘制。
///
/// 六爻自下而上画：阳爻一长横、阴爻两短横，动爻加标记。
/// 不用图片：一是包体，二是不同屏幕下等比缩放会糊。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/shushu/models.dart';

/// 六爻卦象
class HexagramView extends StatelessWidget {
  const HexagramView({
    super.key,
    required this.lines,
    this.showMeta = true,
    this.width = double.infinity,
  });

  /// 自下而上 6 爻
  final List<YaoLine> lines;

  /// 是否显示纳甲/六亲/六神列
  final bool showMeta;
  final double width;

  @override
  Widget build(BuildContext context) {
    if (lines.length != 6) {
      return Text(
        '卦象数据不完整',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.caption,
          color: MjColors.error,
        ),
      );
    }

    // 自下而上渲染 → 视觉上由上往下排，所以反过来
    final ordered = [...lines]..sort((a, b) => b.position.compareTo(a.position));

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in ordered)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  // 爻位号
                  SizedBox(
                    width: 18,
                    child: Text(
                      '${line.position}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10,
                        color: MjColors.textMuted,
                        fontFeatures: MjFont.tabularNums,
                      ),
                    ),
                  ),

                  // 爻线
                  Expanded(
                    child: Row(
                      children: line.yang
                          ? [
                              Expanded(
                                child: Container(
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: line.moving
                                        ? MjColors.goldBright
                                        : MjColors.textPrimary.withValues(
                                            alpha: 0.85,
                                          ),
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                            ]
                          : [
                              Expanded(
                                child: Container(
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: line.moving
                                        ? MjColors.goldBright
                                        : MjColors.textPrimary.withValues(
                                            alpha: 0.85,
                                          ),
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Container(
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: line.moving
                                        ? MjColors.goldBright
                                        : MjColors.textPrimary.withValues(
                                            alpha: 0.85,
                                          ),
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                            ],
                    ),
                  ),

                  // 动爻标记
                  SizedBox(
                    width: 16,
                    child: line.moving
                        ? Text(
                            '×',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              color: MjColors.goldBright,
                            ),
                          )
                        : null,
                  ),

                  // 纳甲 / 六亲 / 六神
                  if (showMeta)
                    SizedBox(
                      width: 96,
                      child: Text(
                        [
                          if (line.relation != null) line.relation!,
                          if (line.ganZhi != null) line.ganZhi!,
                          if (line.beast != null) line.beast!,
                        ].join(' '),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 九宫格（奇门、玄空、太乙）
///
/// [cells] 按洛书方位给出 9 个字符串：巽离坤 / 震中兑 / 艮坎乾。
/// 中宫（索引 4）略亮，因为它是"枢"。
class NineGridView extends StatelessWidget {
  const NineGridView({super.key, required this.cells});

  final List<String> cells;

  @override
  Widget build(BuildContext context) {
    if (cells.length != 9) {
      return Text(
        '九宫数据不完整',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.caption,
          color: MjColors.error,
        ),
      );
    }

    Widget cell(int i, {bool center = false}) {
      return Expanded(
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: center
                  ? MjColors.inkRaised
                  : MjColors.inkCard.withValues(alpha: 0.6),
              border: Border.all(
                color: center
                    ? MjColors.goldLine.withValues(alpha: 0.7)
                    : MjColors.goldLine.withAlpha(0x22),
              ),
            ),
            child: Center(
              child: Text(
                cells[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 9,
                  height: 1.45,
                  color: center ? MjColors.goldBright : MjColors.textSecondary,
                  fontFeatures: MjFont.tabularNums,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [cell(0), cell(1), cell(2)]),
        Row(children: [cell(3), cell(4, center: true), cell(5)]),
        Row(children: [cell(6), cell(7), cell(8)]),
      ],
    );
  }
}

/// 卡牌横排
class CardsView extends StatelessWidget {
  const CardsView({super.key, required this.cards});

  final List<DrawnCard> cards;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(width: MjGrid.s3),
        itemBuilder: (ctx, i) {
          final c = cards[i];
          return AspectRatio(
            aspectRatio: 0.62,
            child: Container(
              padding: const EdgeInsets.all(MjGrid.s3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                color: MjColors.inkCard,
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.position,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 9,
                      color: MjColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s2),
                  Text(
                    c.name,
                    maxLines: 2,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 14,
                      height: 1.25,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (c.reversed)
                    Text(
                      '逆位',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 9,
                        color: MjColors.amber,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
