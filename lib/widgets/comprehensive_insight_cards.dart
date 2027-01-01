/// 综合页三项创意卡片：三盘共振雷达、今日决策罗盘、十年大运节点。
///
/// 计算全部走 `engine/comprehensive_insights.dart` 的缓存入口；
/// 雷达图用 CustomPainter，外包 RepaintBoundary，并缓存几何路径。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/comprehensive_insights.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import 'surface.dart';
import '../state/copy_text.dart';

class ComprehensiveInsightCards extends StatefulWidget {
  const ComprehensiveInsightCards({
    super.key,
    required this.birth,
    this.onNeedChart,
    this.onOpenAi,
  });

  final BirthInfo? birth;
  final VoidCallback? onNeedChart;
  final void Function(BirthInfo birth, String question)? onOpenAi;

  @override
  State<ComprehensiveInsightCards> createState() =>
      _ComprehensiveInsightCardsState();
}

class _ComprehensiveInsightCardsState extends State<ComprehensiveInsightCards> {
  DecisionMatter _matter = DecisionMatter.cooperate;
  int? _openYear;

  @override
  Widget build(BuildContext context) {
    final birth = widget.birth;
    if (birth == null) {
      return _EmptyInsightHint(onNeedChart: widget.onNeedChart);
    }
    final now = DateTime.now();
    final radar = buildTripleResonance(birth, now: now);
    final compass = buildDecisionCompass(
      birth: birth,
      matter: _matter,
      date: now,
    );
    final decade = buildDecadeOutlook(birth, now: now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RadarCard(report: radar, onOpenAi: widget.onOpenAi),
        const SizedBox(height: MjGrid.s4),
        _CompassCard(
          birth: birth,
          report: compass,
          matter: _matter,
          onMatter: (m) => setState(() => _matter = m),
        ),
        const SizedBox(height: MjGrid.s4),
        _DecadeCard(
          birth: birth,
          report: decade,
          openYear: _openYear,
          onToggle: (year) => setState(() {
            _openYear = _openYear == year ? null : year;
          }),
        ),
      ],
    );
  }
}

class _EmptyInsightHint extends StatelessWidget {
  const _EmptyInsightHint({this.onNeedChart});

  final VoidCallback? onNeedChart;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '先有一张命盘，再看共振、罗盘与十年节点',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 18,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '三盘共振、今日决策罗盘与未来十年大运，都会自动读取你已排过的人物。现在还没有记录，先起一张盘再回来即可。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.7,
              color: MjColors.textMuted,
            ),
          ),
          if (onNeedChart != null) ...[
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              label: '去排一张盘',
              onPressed: onNeedChart,
            ),
          ],
        ],
      ),
    );
  }
}

class _PersonBadge extends StatelessWidget {
  const _PersonBadge({required this.birth});

  final BirthInfo birth;

  String get _label {
    final who = (birth.name != null && birth.name!.trim().isNotEmpty)
        ? birth.name!.trim()
        : '命主';
    final gender = birth.gender == 'female' ? '女' : '男';
    final mm = birth.month.toString().padLeft(2, '0');
    final dd = birth.day.toString().padLeft(2, '0');
    return '命主 · $who · ${birth.year}-$mm-$dd · $gender';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.pill),
        color: MjColors.goldLine.withValues(alpha: 0.12),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_outline_rounded, size: 12, color: MjColors.goldBright),
          const SizedBox(width: 5),
          Text(
            _label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.goldBright,
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarCard extends StatelessWidget {
  const _RadarCard({required this.report, this.onOpenAi});

  final TripleResonanceReport report;
  final void Function(BirthInfo birth, String question)? onOpenAi;

  Future<void> _copy(BuildContext context) async {
    await copyToClipboard(report.toPlainText());
    if (!context.mounted) return;
    AppScope.maybeRead(context)?.triggerHaptic();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('三盘共振报告已复制')),
    );
  }

  void _openAi(BuildContext context) {
    onOpenAi?.call(report.birth, report.aiQuestion);
  }

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PersonBadge(birth: report.birth),
          const SizedBox(height: MjGrid.s2),
          Text(
            '三盘共振 · 命理雷达',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 20,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '紫微、八字、吠陀交叉印证，综合均分 ${report.average}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Center(
            child: ResonanceRadarChart(
              scores: [for (final a in report.axes) a.score],
              labels: [for (final a in report.axes) a.label],
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          for (final a in report.axes)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      a.label,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    '${a.score}',
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 13,
                      color: MjColors.goldBright,
                      fontFeatures: MjFont.tabularNums,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '三盘共识亮点',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 15,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          for (final line in report.consensus)
            Text(
              '· $line',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                height: 1.65,
                color: MjColors.textSecondary,
              ),
            ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '分歧提醒',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 15,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          for (final line in report.divergence)
            Text(
              '· $line',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                height: 1.65,
                color: MjColors.textSecondary,
              ),
            ),
          const SizedBox(height: MjGrid.s3),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              MjPillButton(
                label: '一键复制报告',
                filled: false,
                onPressed: () => _copy(context),
              ),
              MjPillButton(
                label: '带入 AI 深度合参',
                onPressed: () => _openAi(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ResonanceRadarChart extends StatelessWidget {
  const ResonanceRadarChart({
    super.key,
    required this.scores,
    required this.labels,
  });

  final List<int> scores;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size(240, 240),
        painter: ResonanceRadarPainter(
          scores: scores,
          labels: labels,
          line: MjColors.goldLine,
          fill: MjColors.goldBright,
          text: MjColors.textSecondary,
          grid: MjColors.goldLine.withValues(alpha: 0.28),
        ),
      ),
    );
  }
}

class ResonanceRadarPainter extends CustomPainter {
  ResonanceRadarPainter({
    required this.scores,
    required this.labels,
    required this.line,
    required this.fill,
    required this.text,
    required this.grid,
  });

  final List<int> scores;
  final List<String> labels;
  final Color line;
  final Color fill;
  final Color text;
  final Color grid;

  static final Map<String, _RadarGeom> _cache = {};

  _RadarGeom _geom(Size size) {
    final key =
        '${size.width.toStringAsFixed(1)}x${size.height.toStringAsFixed(1)}|${scores.join(',')}';
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return hit;
    }
    final geom = _RadarGeom.build(size, scores);
    _cache[key] = geom;
    while (_cache.length > 24) {
      _cache.remove(_cache.keys.first);
    }
    return geom;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final geom = _geom(size);
    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = grid;
    for (final ring in geom.rings) {
      canvas.drawPath(ring, gridPaint);
    }
    for (final axis in geom.axes) {
      canvas.drawLine(geom.center, axis, gridPaint);
    }
    canvas.drawPath(
      geom.valuePath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = fill.withValues(alpha: 0.18),
    );
    canvas.drawPath(
      geom.valuePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = line,
    );
    for (var i = 0; i < geom.dots.length; i++) {
      canvas.drawCircle(geom.dots[i], 3, Paint()..color = fill);
    }
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < labels.length && i < geom.labelOffsets.length; i++) {
      tp.text = TextSpan(
        text: labels[i],
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 10,
          color: text,
        ),
      );
      tp.layout();
      final o = geom.labelOffsets[i];
      tp.paint(canvas, Offset(o.dx - tp.width / 2, o.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant ResonanceRadarPainter oldDelegate) {
    return oldDelegate.scores.join() != scores.join() ||
        oldDelegate.line != line ||
        oldDelegate.fill != fill;
  }
}

class _RadarGeom {
  _RadarGeom({
    required this.center,
    required this.rings,
    required this.axes,
    required this.valuePath,
    required this.dots,
    required this.labelOffsets,
  });

  final Offset center;
  final List<Path> rings;
  final List<Offset> axes;
  final Path valuePath;
  final List<Offset> dots;
  final List<Offset> labelOffsets;

  factory _RadarGeom.build(Size size, List<int> scores) {
    final n = math.max(3, scores.length);
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.32;
    Offset at(int i, double r) {
      final angle = -math.pi / 2 + (2 * math.pi * i / n);
      return Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
    }

    Path polygon(double r) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final p = at(i, r);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      return path;
    }

    final rings = [polygon(radius * 0.33), polygon(radius * 0.66), polygon(radius)];
    final axes = [for (var i = 0; i < n; i++) at(i, radius)];
    final valuePath = Path();
    final dots = <Offset>[];
    for (var i = 0; i < n; i++) {
      final v = (i < scores.length ? scores[i] : 0).clamp(0, 100) / 100.0;
      final p = at(i, radius * v);
      dots.add(p);
      if (i == 0) {
        valuePath.moveTo(p.dx, p.dy);
      } else {
        valuePath.lineTo(p.dx, p.dy);
      }
    }
    valuePath.close();
    final labels = [
      for (var i = 0; i < n; i++) at(i, radius + 22),
    ];
    return _RadarGeom(
      center: center,
      rings: rings,
      axes: axes,
      valuePath: valuePath,
      dots: dots,
      labelOffsets: labels,
    );
  }
}

class _CompassCard extends StatelessWidget {
  const _CompassCard({
    required this.birth,
    required this.report,
    required this.matter,
    required this.onMatter,
  });

  final BirthInfo birth;
  final DecisionCompassReport report;
  final DecisionMatter matter;
  final ValueChanged<DecisionMatter> onMatter;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PersonBadge(birth: birth),
          const SizedBox(height: MjGrid.s2),
          Text(
            '今日决策罗盘 · 问事速断',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 20,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '流日 ${report.dayPillar} · 十神 ${report.liuRiTenGod}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final m in DecisionMatter.values)
                GestureDetector(
                  onTap: () => onMatter(m),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      border: Border.all(
                        color: m == matter
                            ? MjColors.goldLine.withValues(alpha: 0.55)
                            : MjColors.goldLine.withValues(alpha: 0.2),
                      ),
                      color: m == matter
                          ? MjColors.goldBright.withValues(alpha: 0.14)
                          : null,
                    ),
                    child: Text(
                      m.label,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        fontWeight:
                            m == matter ? FontWeight.w600 : FontWeight.w400,
                        color: m == matter
                            ? MjColors.goldBright
                            : MjColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
          Row(
            children: [
              Text(
                '${report.score}',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 34,
                  color: MjColors.goldBright,
                  fontFeatures: MjFont.tabularNums,
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  border: Border.all(
                    color: MjColors.error.withValues(alpha: 0.55),
                  ),
                  color: MjColors.error.withValues(alpha: 0.10),
                ),
                child: Text(
                  report.seal,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 14,
                    color: MjColors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '黄金时辰  ${report.bestHour}  ${report.bestHourRange}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '有利方位  ${report.direction}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            report.advice,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            report.pitfall,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.65,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _DecadeCard extends StatelessWidget {
  const _DecadeCard({
    required this.birth,
    required this.report,
    required this.openYear,
    required this.onToggle,
  });

  final BirthInfo birth;
  final DecadeOutlookReport report;
  final int? openYear;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PersonBadge(birth: birth),
          const SizedBox(height: MjGrid.s2),
          Text(
            '人生大运关键节点速览',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 20,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '自 ${report.startYear} 年起十年流年，点选年份可展开干支与建议',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: report.years.length,
              separatorBuilder: (_, __) => const SizedBox(width: MjGrid.s2),
              itemBuilder: (context, i) {
                final y = report.years[i];
                final open = openYear == y.year;
                final tone = y.kind == DecadeNodeKind.opportunity
                    ? MjColors.jade
                    : MjColors.liquidCopper;
                return GestureDetector(
                  onTap: () => onToggle(y.year),
                  child: Container(
                    width: 86,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.inner),
                      border: Border.all(
                        color: open
                            ? tone.withValues(alpha: 0.7)
                            : MjColors.goldLine.withValues(alpha: 0.22),
                      ),
                      color: tone.withValues(alpha: open ? 0.16 : 0.08),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${y.year}',
                          style: TextStyle(
                            fontFamily: MjFont.mono,
                            fontSize: 13,
                            color: MjColors.textPrimary,
                            fontFeatures: MjFont.tabularNums,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          y.kindLabel,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            color: tone,
                          ),
                        ),
                        Text(
                          '${y.score}',
                          style: TextStyle(
                            fontFamily: MjFont.mono,
                            fontSize: 12,
                            color: MjColors.textMuted,
                            fontFeatures: MjFont.tabularNums,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (openYear != null) ...[
            const SizedBox(height: MjGrid.s3),
            Builder(builder: (context) {
              final y = report.years.firstWhere(
                (e) => e.year == openYear,
                orElse: () => report.years.first,
              );
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(MjGrid.s3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.inner),
                  color: MjColors.inkRaised,
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${y.year}  ${y.ganZhi}  ·  ${y.kindLabel}',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 16,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '大运 ${y.daYun}  ·  十神 ${y.tenGod}  ·  动能 ${y.score}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      y.advice,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        height: 1.7,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
