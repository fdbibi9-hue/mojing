/// 个人运势折线图：致敬人生走势线的墨金编辑风。
///
/// 仅用 CustomPainter 绘制平滑折线、面积填充、基准线与峰谷标记；
/// 外包 RepaintBoundary，不用 BackdropFilter。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/personal_almanac.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import 'ink_paper.dart';
import '../state/copy_text.dart';

/// 完整「个人运势趋势」模块：周期切换 + 折线 + 峰谷 + 复制。
class PersonalFortuneTrend extends StatefulWidget {
  const PersonalFortuneTrend({
    super.key,
    required this.birth,
    this.from,
    this.onViewDay,
  });

  final BirthInfo birth;
  final DateTime? from;
  final ValueChanged<String>? onViewDay;

  @override
  State<PersonalFortuneTrend> createState() => _PersonalFortuneTrendState();
}

class _PersonalFortuneTrendState extends State<PersonalFortuneTrend> {
  FortunePeriod _period = FortunePeriod.week;
  late FortuneCurve _curve;
  int _picked = 0;

  @override
  void initState() {
    super.initState();
    _rebuildCurve();
  }

  @override
  void didUpdateWidget(covariant PersonalFortuneTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.birth.year != widget.birth.year ||
        oldWidget.birth.month != widget.birth.month ||
        oldWidget.birth.day != widget.birth.day ||
        oldWidget.birth.hour != widget.birth.hour ||
        oldWidget.birth.gender != widget.birth.gender ||
        oldWidget.from != widget.from) {
      _rebuildCurve();
    }
  }

  void _rebuildCurve() {
    _curve = buildFortuneCurve(
      birth: widget.birth,
      period: _period,
      from: widget.from,
    );
    _picked = 0;
  }

  Future<void> _copy() async {
    await copyToClipboard(_curve.toPlainText());
    if (!mounted) return;
    AppScope.maybeRead(context)?.triggerHaptic();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('个人运势报告已复制')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final point = _curve.points[_picked.clamp(0, _curve.points.length - 1)];
    return RepaintBoundary(
      child: MjInkPaper(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '个人运势趋势',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_curve.natal.displayName} · 日主${_curve.natal.dayMasterStem}${_curve.natal.dayMasterElement} · ${_curve.natal.strengthLevel}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in FortunePeriod.values)
                  MjInkCapsule(
                    label: p.label,
                    active: _period == p,
                    onTap: () {
                      if (_period == p) return;
                      setState(() {
                        _period = p;
                        _rebuildCurve();
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: MjGrid.s3),
            _HighlightCard(
              point: point,
              period: _period,
              onViewDay: widget.onViewDay,
            ),
            const SizedBox(height: MjGrid.s3),
            SizedBox(
              height: 196,
              width: double.infinity,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) =>
                        _pickFromX(d.localPosition.dx, constraints.maxWidth),
                    onHorizontalDragUpdate: (d) =>
                        _pickFromX(d.localPosition.dx, constraints.maxWidth),
                    child: CustomPaint(
                      painter: _FortuneLinePainter(
                        points: _curve.points,
                        picked: _picked,
                      ),
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '点选或横向拖动查看节点 · 虚线为 60 分平线 / 80 分大吉线',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            _RankStrip(title: '高峰期 前三名', items: _curve.peaks, good: true),
            const SizedBox(height: MjGrid.s2),
            _RankStrip(title: '需稳守期 前三名', items: _curve.troughs, good: false),
            const SizedBox(height: MjGrid.s3),
            Align(
              alignment: Alignment.centerLeft,
              child: MjInkCapsule(
                label: '一键复制个人运势报告',
                active: true,
                onTap: _copy,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _pickFromX(double dx, double width) {
    final n = _curve.points.length;
    if (n <= 0) return;
    const left = _FortuneLinePainter.mLeft;
    const right = _FortuneLinePainter.mRight;
    final plotW = math.max(1.0, width - left - right);
    final step = n == 1 ? plotW : plotW / (n - 1);
    final i = n == 1
        ? 0
        : (((dx - left) / step).round()).clamp(0, n - 1);
    if (i != _picked) {
      AppScope.maybeRead(context)?.triggerHaptic();
      setState(() => _picked = i);
    }
  }
}

class _HighlightCard extends StatelessWidget {
  const _HighlightCard({
    required this.point,
    required this.period,
    this.onViewDay,
  });

  final FortuneCurvePoint point;
  final FortunePeriod period;
  final ValueChanged<String>? onViewDay;

  @override
  Widget build(BuildContext context) {
    final canJump = onViewDay != null &&
        point.date != null &&
        (period == FortunePeriod.week || period == FortunePeriod.month);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.inkRaised,
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${point.label}  ${point.ganZhi}',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '${point.score} · ${point.fortune}',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 13,
                  color: MjColors.goldBright,
                  fontFeatures: MjFont.tabularNums,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${period == FortunePeriod.year ? '流月' : '流日'}十神 ${point.tenGod}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            point.interaction,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.55,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            point.note,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.55,
              color: MjColors.textMuted,
            ),
          ),
          if (canJump) ...[
            const SizedBox(height: 8),
            MjInkCapsule(
              label: '查看当日黄历',
              active: true,
              onTap: () => onViewDay!(point.date!),
            ),
          ],
        ],
      ),
    );
  }
}

class _RankStrip extends StatelessWidget {
  const _RankStrip({
    required this.title,
    required this.items,
    required this.good,
  });

  final String title;
  final List<FortuneCurvePoint> items;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final tone = good ? MjColors.jade : MjColors.liquidCopper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            color: tone,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in items)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  color: tone.withValues(alpha: 0.10),
                  border: Border.all(color: tone.withValues(alpha: 0.35)),
                ),
                child: Text(
                  '${p.label} ${p.score}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: tone,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _FortuneLinePainter extends CustomPainter {
  _FortuneLinePainter({required this.points, required this.picked});

  final List<FortuneCurvePoint> points;
  final int picked;

  static const double mLeft = 28;
  static const double mRight = 10;
  static const double mTop = 12;
  static const double mBottom = 22;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final plotW = math.max(1.0, size.width - mLeft - mRight);
    final plotH = math.max(1.0, size.height - mTop - mBottom);
    final n = points.length;

    double x(int i) => n == 1 ? mLeft + plotW / 2 : mLeft + plotW * i / (n - 1);
    double y(int score) => mTop + ((100 - score.clamp(0, 100)) / 100) * plotH;

    final grid = Paint()
      ..color = MjColors.goldLine.withValues(alpha: 0.14)
      ..strokeWidth = 0.6;
    final base60 = Paint()
      ..color = MjColors.amber.withValues(alpha: 0.55)
      ..strokeWidth = 0.9;
    final base80 = Paint()
      ..color = MjColors.jade.withValues(alpha: 0.55)
      ..strokeWidth = 0.9;

    void dash(Paint paint, double yy) {
      const dashW = 4.0;
      const gap = 3.0;
      var cx = mLeft;
      while (cx < size.width - mRight) {
        canvas.drawLine(
          Offset(cx, yy),
          Offset(math.min(cx + dashW, size.width - mRight), yy),
          paint,
        );
        cx += dashW + gap;
      }
    }

    for (final v in const [20, 40, 100]) {
      canvas.drawLine(
        Offset(mLeft, y(v)),
        Offset(size.width - mRight, y(v)),
        grid,
      );
    }
    dash(base60, y(60));
    dash(base80, y(80));

    void axisLabel(String text, double yy, Color color) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontFamily: MjFont.sans, fontSize: 9, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, yy - tp.height / 2));
    }

    axisLabel('80', y(80), MjColors.jade);
    axisLabel('60', y(60), MjColors.amber);

    final line = Path()..moveTo(x(0), y(points[0].score));
    for (var i = 1; i < n; i++) {
      final x0 = x(i - 1);
      final y0 = y(points[i - 1].score);
      final x1 = x(i);
      final y1 = y(points[i].score);
      final cx = (x0 + x1) / 2;
      line.cubicTo(cx, y0, cx, y1, x1, y1);
    }

    final fill = Path.from(line)
      ..lineTo(x(n - 1), mTop + plotH)
      ..lineTo(x(0), mTop + plotH)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          MjColors.goldBright.withValues(alpha: 0.28),
          MjColors.goldBright.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(mLeft, mTop, plotW, plotH));
    canvas.drawPath(fill, fillPaint);

    canvas.drawPath(
      line,
      Paint()
        ..color = MjColors.goldBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final scores = [for (final p in points) p.score];
    final maxS = scores.reduce(math.max);
    final minS = scores.reduce(math.min);
    for (var i = 0; i < n; i++) {
      final peak = points[i].score == maxS;
      final trough = points[i].score == minS && minS != maxS;
      if (!peak && !trough && i != picked) continue;
      canvas.drawCircle(
        Offset(x(i), y(points[i].score)),
        i == picked ? 4.2 : 3.2,
        Paint()
          ..color = peak
              ? MjColors.jade
              : trough
                  ? MjColors.liquidCopper
                  : MjColors.goldBright,
      );
    }

    final anchor = points.indexWhere((e) => e.isAnchor);
    if (anchor >= 0) {
      final ax = x(anchor);
      canvas.drawLine(
        Offset(ax, mTop),
        Offset(ax, mTop + plotH),
        Paint()
          ..color = MjColors.goldLine.withValues(alpha: 0.55)
          ..strokeWidth = 1,
      );
    }

    final labelStep = n <= 7 ? 1 : (n <= 12 ? 1 : 5);
    for (var i = 0; i < n; i += labelStep) {
      final tp = TextPainter(
        text: TextSpan(
          text: points[i].label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 9,
            color: i == picked ? MjColors.goldBright : MjColors.textMuted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (x(i) - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(tx, size.height - mBottom + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _FortuneLinePainter oldDelegate) {
    if (oldDelegate.picked != picked) return true;
    if (identical(oldDelegate.points, points)) return false;
    if (oldDelegate.points.length != points.length) return true;
    for (var i = 0; i < points.length; i++) {
      final a = oldDelegate.points[i];
      final b = points[i];
      if (a.key != b.key || a.score != b.score || a.isAnchor != b.isAnchor) {
        return true;
      }
    }
    return false;
  }
}

/// 五维分项条。
class PersonalFiveDimBars extends StatelessWidget {
  const PersonalFiveDimBars({super.key, required this.fortune});

  final PersonalDayFortune fortune;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('事业', fortune.career, fortune.careerNote),
      ('财运', fortune.wealth, fortune.wealthNote),
      ('感情', fortune.love, fortune.loveNote),
      ('健康', fortune.health, fortune.healthNote),
      ('贵人', fortune.noble, fortune.nobleNote),
    ];
    return Column(
      children: [
        for (final r in rows) ...[
          _DimRow(label: r.$1, score: r.$2, note: r.$3),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _DimRow extends StatelessWidget {
  const _DimRow({
    required this.label,
    required this.score,
    required this.note,
  });

  final String label;
  final int score;
  final String note;

  @override
  Widget build(BuildContext context) {
    final t = score.clamp(0, 100) / 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 36,
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(MjRadius.pill),
                child: SizedBox(
                  height: 6,
                  child: Stack(
                    children: [
                      ColoredBox(
                        color: MjColors.goldLine.withValues(alpha: 0.18),
                        child: const SizedBox.expand(),
                      ),
                      FractionallySizedBox(
                        widthFactor: t,
                        child: ColoredBox(
                          color: MjColors.goldBright,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$score',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 12,
                color: MjColors.goldBright,
                fontFeatures: MjFont.tabularNums,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 36, top: 2),
          child: Text(
            note,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}
