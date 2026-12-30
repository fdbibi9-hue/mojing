/// 综合页 7 大生活场景的扩展可视化与本地推演卡片（v2.6.4）。
///
/// 全部严格绑定单个已排盘命主（双人快测绑定两位已排盘命主），
/// 纯轻量化绘制，零蓝色，不占用额外 BackdropFilter 玻璃预算。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../domain/models/cast_history.dart';
import '../engine/comprehensive_extras_engine.dart';
import '../engine/types.dart';
import 'ink_paper.dart';
import 'surface.dart';
import '../state/ux_copy.dart';

/// 通用顶部标签：标出「本地免费」或「AI 解读 · 消耗积分」，价格与权益完全透明。
class MjCostBadge extends StatelessWidget {
  const MjCostBadge({super.key, this.isAi = false, this.label});

  final bool isAi;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = label ?? (isAi ? 'AI 详批 · 消耗积分' : '本地免费');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.pill),
        color: isAi
            ? MjColors.goldBright.withValues(alpha: 0.16)
            : MjColors.surfaceSubtle,
        border: Border.all(
          color: isAi
              ? MjColors.goldBright.withValues(alpha: 0.45)
              : MjColors.hairline,
          width: 0.8,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: isAi ? MjColors.goldBright : MjColors.textMuted,
        ),
      ),
    );
  }
}

Widget _cardHeader({
  required String title,
  required String subtitle,
  bool isAi = false,
  String? badgeLabel,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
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
      MjCostBadge(isAi: isAi, label: badgeLabel),
    ],
  );
}

// ---------------------------------------------------------------------------
// 1. 年度运势提要 + 12 个月流月走势卡
// ---------------------------------------------------------------------------
class AnnualAndMonthlyCard extends StatefulWidget {
  const AnnualAndMonthlyCard({
    super.key,
    required this.birth,
    this.onAskAi,
  });

  final BirthInfo birth;
  final void Function(String question)? onAskAi;

  @override
  State<AnnualAndMonthlyCard> createState() => _AnnualAndMonthlyCardState();
}

class _AnnualAndMonthlyCardState extends State<AnnualAndMonthlyCard> {
  int _selectedMonth = DateTime.now().month;

  @override
  Widget build(BuildContext context) {
    final summary = ComprehensiveExtrasEngine.buildAnnualSummary(widget.birth);
    final active = summary.months[(_selectedMonth - 1).clamp(0, 11)];

    return MjPaperCard(
      key: const ValueKey('comp-annual-monthly-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '${summary.year} 年度运势提要 · 流月走势',
            subtitle: '按你的生辰推演全年节奏，点月份看当月建议',
          ),
          const SizedBox(height: MjGrid.s3),
          Container(
            padding: const EdgeInsets.all(MjGrid.s3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              color: MjColors.goldLine.withValues(alpha: 0.10),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.theme,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 15,
                          color: MjColors.goldBright,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final h in summary.highlights)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '· $h',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11.5,
                              height: 1.5,
                              color: MjColors.textSecondary,
                            ),
                          ),
                        ),
                      Text(
                        '· 提醒：${summary.caution}',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.5,
                          color: MjColors.amber,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: MjGrid.s3),
                Column(
                  children: [
                    Text(
                      '${summary.score}',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: MjColors.goldBright,
                      ),
                    ),
                    Text(
                      '年度指数',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final m in summary.months)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedMonth = m.month),
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 14,
                            height: ((m.score - 30) * 0.95).clamp(14, 62),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              color: m.month == _selectedMonth
                                  ? MjColors.goldBright
                                  : (m.score >= 78
                                      ? MjColors.goldLine.withValues(alpha: 0.55)
                                      : MjColors.textMuted.withValues(alpha: 0.28)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${m.month}',
                            style: TextStyle(
                              fontFamily: MjFont.mono,
                              fontSize: 10.5,
                              fontWeight: m.month == _selectedMonth
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: m.month == _selectedMonth
                                  ? MjColors.goldBright
                                  : MjColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(MjGrid.s3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              color: MjColors.surfaceSubtle,
            ),
            child: Text(
              '${active.month}月（${active.score} 分 · ${active.tag}）：${active.tip}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                height: 1.55,
                color: MjColors.textPrimary,
              ),
            ),
          ),
          if (widget.onAskAi != null) ...[
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              label: 'AI 深度详批 ${summary.year} 流年流月（点击开始 · 消耗积分）',
              expand: true,
              filled: false,
              onPressed: () => widget.onAskAi!(
                '请结合我的命盘，详细解读 ${summary.year} 年的年度主线与 12 个月流月重点，尤其是高能月与稳守月的实操建议。',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. 每周提醒（本周 7 天节奏卡）
// ---------------------------------------------------------------------------
class WeeklyReminderCard extends StatelessWidget {
  const WeeklyReminderCard({super.key, required this.birth});

  final BirthInfo birth;

  @override
  Widget build(BuildContext context) {
    final days = ComprehensiveExtrasEngine.buildWeeklyGuide(birth);
    return MjPaperCard(
      key: const ValueKey('comp-weekly-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '每周提醒 · 本周 7 天节奏',
            subtitle: '结合个人喜用与每日黄历，一眼看清哪天适合发力',
          ),
          const SizedBox(height: MjGrid.s3),
          for (final d in days)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 68,
                    child: Text(
                      '${d.weekday} ${d.dateLabel}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        fontWeight: d.isPeak ? FontWeight.w600 : FontWeight.w400,
                        color: d.isPeak ? MjColors.goldBright : MjColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      d.focus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      color: d.isPeak
                          ? MjColors.goldBright.withValues(alpha: 0.16)
                          : MjColors.surfaceSubtle,
                    ),
                    child: Text(
                      d.isPeak ? '高能 ${d.score}' : '${d.score} 分',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 10.5,
                        color: d.isPeak ? MjColors.goldBright : MjColors.textMuted,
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

// ---------------------------------------------------------------------------
// 3. 五行元素平衡雷达图卡
// ---------------------------------------------------------------------------
class FiveElementsRadarCard extends StatelessWidget {
  const FiveElementsRadarCard({super.key, required this.birth});

  final BirthInfo birth;

  @override
  Widget build(BuildContext context) {
    final bal = ComprehensiveExtrasEngine.buildFiveElementsBalance(birth);
    return MjPaperCard(
      key: const ValueKey('comp-five-elements-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '五行元素平衡雷达',
            subtitle: '按真实四柱统计木火土金水能量，看性格底色与补益方向',
          ),
          const SizedBox(height: MjGrid.s3),
          Center(
            child: SizedBox(
              width: 210,
              height: 196,
              child: CustomPaint(
                painter: _FiveElementRadarPainter(
                  scores: bal.scores,
                  lineColor: MjColors.goldLine,
                  fillColor: MjColors.goldBright.withValues(alpha: 0.22),
                  strokeColor: MjColors.goldBright,
                  textColor: MjColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            bal.summary,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.55,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            bal.advice,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.55,
              color: MjColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FiveElementRadarPainter extends CustomPainter {
  _FiveElementRadarPainter({
    required this.scores,
    required this.lineColor,
    required this.fillColor,
    required this.strokeColor,
    required this.textColor,
  });

  final List<FiveElementScore> scores;
  final Color lineColor;
  final Color fillColor;
  final Color strokeColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 4);
    final radius = math.min(size.width, size.height) * 0.36;
    final gridPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    Offset pointAt(int i, double r) {
      final angle = -math.pi / 2 + (2 * math.pi * i / 5);
      return Offset(center.dx + r * math.cos(angle), center.dy + r * math.sin(angle));
    }

    for (final ratio in [0.35, 0.68, 1.0]) {
      final p = Path();
      for (var i = 0; i < 5; i++) {
        final pt = pointAt(i, radius * ratio);
        if (i == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      p.close();
      canvas.drawPath(p, gridPaint);
    }

    for (var i = 0; i < 5; i++) {
      canvas.drawLine(center, pointAt(i, radius), gridPaint);
    }

    final dataPath = Path();
    for (var i = 0; i < scores.length && i < 5; i++) {
      final ratio = (scores[i].score / 100.0).clamp(0.15, 1.0);
      final pt = pointAt(i, radius * ratio);
      if (i == 0) {
        dataPath.moveTo(pt.dx, pt.dy);
      } else {
        dataPath.lineTo(pt.dx, pt.dy);
      }
    }
    dataPath.close();
    canvas.drawPath(dataPath, Paint()..color = fillColor);
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    for (var i = 0; i < scores.length && i < 5; i++) {
      final lp = pointAt(i, radius + 18);
      final tp = TextPainter(
        text: TextSpan(
          text: '${scores[i].element} ${scores[i].score}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            color: textColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(lp.dx - tp.width / 2, lp.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _FiveElementRadarPainter old) =>
      old.scores != scores;
}

// ---------------------------------------------------------------------------
// 4. 事业财运专项卡 + 健康作息节律卡
// ---------------------------------------------------------------------------
class CareerWealthCard extends StatelessWidget {
  const CareerWealthCard({super.key, required this.birth, this.onAskAi});

  final BirthInfo birth;
  final void Function(String question)? onAskAi;

  @override
  Widget build(BuildContext context) {
    final cw = ComprehensiveExtrasEngine.buildCareerWealthBrief(birth);
    return MjPaperCard(
      key: const ValueKey('comp-career-wealth-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '事业与财运速览',
            subtitle: '结合官禄宫、财帛宫与五行喜用，先免费看核心节奏',
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Expanded(
                child: _MetricTile(label: '事业势能', value: '${cw.careerScore} 分'),
              ),
              const SizedBox(width: MjGrid.s2),
              Expanded(
                child: _MetricTile(label: '财运稳健度', value: '${cw.wealthScore} 分'),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Text('· ${cw.careerStyle}', style: _bodyStyle()),
          const SizedBox(height: 4),
          Text('· ${cw.wealthTip}', style: _bodyStyle()),
          const SizedBox(height: 4),
          Text('· ${cw.action}', style: _bodyStyle()),
          if (onAskAi != null) ...[
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              label: 'AI 事业财运深度规划（点击开始 · 消耗积分）',
              expand: true,
              filled: false,
              onPressed: () => onAskAi!(
                '请围绕我的官禄宫、财帛宫和八字财官格局，深入分析最适合的职业赛道、赚钱节奏与未来 3 年财务注意事项。',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class HealthRhythmCard extends StatelessWidget {
  const HealthRhythmCard({super.key, required this.birth});

  final BirthInfo birth;

  @override
  Widget build(BuildContext context) {
    final hr = ComprehensiveExtrasEngine.buildHealthRhythmBrief(birth);
    return MjPaperCard(
      key: const ValueKey('comp-health-rhythm-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '健康与作息节律建议',
            subtitle: '按五行偏弱（偏弱：${hr.weakElement}）给出日常养护参考，不代替医疗诊断',
          ),
          const SizedBox(height: MjGrid.s3),
          Text('· 重点留心：${hr.focusOrgan}', style: _bodyStyle()),
          const SizedBox(height: 4),
          Text('· 作息节奏：${hr.sleepTip}', style: _bodyStyle()),
          const SizedBox(height: 4),
          Text('· 饮食偏向：${hr.dietTip}', style: _bodyStyle()),
          const SizedBox(height: 4),
          Text('· 减压方式：${hr.relaxTip}', style: _bodyStyle()),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. 择日与开运（近期吉日吉时 + 幸运色/数字/方位）
// ---------------------------------------------------------------------------
class LuckyAndAuspiciousCard extends StatelessWidget {
  const LuckyAndAuspiciousCard({super.key, required this.birth});

  final BirthInfo birth;

  @override
  Widget build(BuildContext context) {
    final luckyDays = ComprehensiveExtrasEngine.buildLuckyDaysGuide(birth);
    final guide = ComprehensiveExtrasEngine.buildLuckyElements(birth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MjPaperCard(
          key: const ValueKey('comp-lucky-days-card'),
          padding: const EdgeInsets.all(MjGrid.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cardHeader(
                title: '近期专属吉日与吉时推荐',
                subtitle: '复用黄历数据，从未来 7 天为你挑出最顺手的 3 个好日子',
              ),
              const SizedBox(height: MjGrid.s3),
              for (final d in luckyDays)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(MjGrid.s3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.inner),
                    color: MjColors.surfaceSubtle,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${d.dateLabel}（${d.weekday}）',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: MjColors.goldBright,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '契合度 ${d.score} 分',
                            style: TextStyle(
                              fontFamily: MjFont.mono,
                              fontSize: 11,
                              color: MjColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '推荐吉时：${d.bestHour} · 宜：${d.yiSummary}',
                        style: _bodyStyle(),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjPaperCard(
          key: const ValueKey('comp-lucky-elements-card'),
          padding: const EdgeInsets.all(MjGrid.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cardHeader(
                title: '幸运色 · 幸运数字 · 开运方位',
                subtitle: '根据本命喜用「${guide.favorableElement}」生成，日常穿搭办公可参考',
              ),
              const SizedBox(height: MjGrid.s3),
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: '幸运色',
                      value: guide.colors.take(2).join(' / '),
                    ),
                  ),
                  const SizedBox(width: MjGrid.s2),
                  Expanded(
                    child: _MetricTile(
                      label: '幸运数字',
                      value: guide.numbers.join(' · '),
                    ),
                  ),
                  const SizedBox(width: MjGrid.s2),
                  Expanded(
                    child: _MetricTile(
                      label: '开运方位',
                      value: guide.direction,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s2),
              Text(guide.dailyTip, style: _bodyStyle()),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 6. 双人关系快速本地匹配（两个已排盘的人）
// ---------------------------------------------------------------------------
class QuickPairMatchCard extends StatefulWidget {
  const QuickPairMatchCard({
    super.key,
    required this.primary,
    required this.allBirths,
    required this.onOpenHeming,
  });

  final BirthInfo primary;
  final List<BirthInfo> allBirths;
  final VoidCallback onOpenHeming;

  @override
  State<QuickPairMatchCard> createState() => _QuickPairMatchCardState();
}

class _QuickPairMatchCardState extends State<QuickPairMatchCard> {
  int _partnerIdx = 0;

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final b in widget.allBirths)
        if (b.year != widget.primary.year ||
            b.month != widget.primary.month ||
            b.day != widget.primary.day ||
            b.hour != widget.primary.hour ||
            (b.name ?? '') != (widget.primary.name ?? ''))
          b,
    ];
    if (others.isEmpty) {
      return MjPaperCard(
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardHeader(
              title: '双人关系快速匹配',
              subtitle: '再多排一位亲友或伴侣的命盘，这里就能立刻免费看两人的五行默契度',
            ),
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              label: '去紫微合盘录入另一位 →',
              expand: true,
              filled: false,
              onPressed: widget.onOpenHeming,
            ),
          ],
        ),
      );
    }

    final partner = others[_partnerIdx.clamp(0, others.length - 1)];
    final match = ComprehensiveExtrasEngine.buildQuickPairMatch(
      widget.primary,
      partner,
    );

    String labelOf(BirthInfo b) =>
        (b.name != null && b.name!.trim().isNotEmpty)
            ? b.name!.trim()
            : '${b.year}-${b.month}-${b.day}';

    return MjPaperCard(
      key: const ValueKey('comp-quick-pair-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '双人关系快速匹配',
            subtitle: '选择另一位已排盘的人，实时对照五行互补与默契分',
          ),
          const SizedBox(height: MjGrid.s3),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (var i = 0; i < others.length && i < 6; i++)
                MjInkCapsule(
                  label: labelOf(others[i]),
                  active: i == _partnerIdx.clamp(0, others.length - 1),
                  onTap: () => setState(() => _partnerIdx = i),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Container(
            padding: const EdgeInsets.all(MjGrid.s3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              color: MjColors.goldLine.withValues(alpha: 0.10),
            ),
            child: Row(
              children: [
                Text(
                  '${match.score}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: MjColors.goldBright,
                  ),
                ),
                const SizedBox(width: MjGrid.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${labelOf(widget.primary)} × ${labelOf(partner)} · ${match.level}',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 14,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(match.elementNote, style: _bodyStyle()),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Text('· ${match.harmonyPoint}', style: _bodyStyle()),
          const SizedBox(height: 4),
          Text('· ${match.tip}', style: _bodyStyle()),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 7. 多术数结论对照卡（紫微 / 八字 / 吠陀 / 西洋占星 / 近期塔罗等起课）
// ---------------------------------------------------------------------------
class MultiMethodCompareCard extends StatelessWidget {
  const MultiMethodCompareCard({
    super.key,
    required this.birth,
    this.recentCasts = const [],
  });

  final BirthInfo birth;
  final List<CastHistoryEntry> recentCasts;

  @override
  Widget build(BuildContext context) {
    final rows = ComprehensiveExtrasEngine.buildMultiMethodCompare(
      birth,
      recentCasts: recentCasts,
    );
    return MjPaperCard(
      key: const ValueKey('comp-multi-method-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: '多术数结论一站对照',
            subtitle: '把紫微、八字、吠陀、西洋占星与你近期的占卜起课放在一起比对',
          ),
          const SizedBox(height: MjGrid.s3),
          for (final r in rows)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(MjGrid.s3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                color: MjColors.surfaceSubtle,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 66,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      r.system,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.headline,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(r.detail, style: _bodyStyle()),
                      ],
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

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.surfaceSubtle,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: MjColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _bodyStyle() => TextStyle(
      fontFamily: MjFont.sans,
      fontSize: 12,
      height: 1.55,
      color: MjColors.textSecondary,
    );


/// 综合页顶部「今日概览」：一句话结论 + 倾向 + 重点提示（本地规则）。
class TodayOverviewCard extends StatelessWidget {
  const TodayOverviewCard({super.key, required this.birth});

  final BirthInfo birth;

  @override
  Widget build(BuildContext context) {
    final brief = ComprehensiveExtrasEngine.buildTodayOverview(birth);
    Color tone;
    switch (brief.tendencyLabel) {
      case '较顺':
        tone = MjColors.goldBright;
        break;
      case '需留意':
        tone = MjColors.amber;
        break;
      default:
        tone = MjColors.textSecondary;
    }
    return MjPaperCard(
      key: const ValueKey('comp-today-overview'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            title: MjUxCopy.todayOverviewTitle,
            subtitle: MjUxCopy.todayOverviewSubtitle,
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  color: tone.withValues(alpha: 0.14),
                  border: Border.all(color: tone.withValues(alpha: 0.45)),
                ),
                child: Text(
                  '整体 · ${brief.tendencyLabel}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: tone,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '参考分 ${brief.score}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            brief.summary,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 16,
              height: 1.45,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          for (final tip in brief.highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '· ',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      color: MjColors.goldBright,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        height: 1.5,
                        color: MjColors.textSecondary,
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
