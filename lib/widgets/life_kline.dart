/// LifeKLine — 人生 K 线图（10 套术数共用）。
///
/// 结构与交互：
/// - 入场卡：⛶ LIFE K-LINE · 算法演示 / 人生 K 线 / {体系} · 100 年流年 / 全屏 →
/// - 全屏顶部：差异提示、标题、图例（吉绿/凶红/MA10）、100 根蜡烛 + MA10 + 峰值★
/// - 点选/拖动查看年份 + 底部 OHLC 明细 + 峰谷/百年均分/口径说明
/// 配色：UP 绿 rgb(46,158,107)、DOWN 红 rgb(193,72,59)。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/lifekline.dart';

const Color _up = Color(0xFF2E9E6B); // rgb(46,158,107)
const Color _down = Color(0xFFC1483B); // rgb(193,72,59)

/// 各术数口径不同，页面顶部固定提示。
const String kLifeKLineNotice =
    '不同术数的侧重点不一样 可能每一个和每一个都有不同的解释，如果有差异是正常的';

const Map<KLineSystem, String> _systemLabel = {
  KLineSystem.bazi: '子平八字',
  KLineSystem.ziwei: '紫微斗数',
  KLineSystem.wuyun: '五运六气',
  KLineSystem.huangji: '皇极经世',
  KLineSystem.yizhang: '达摩一掌经',
  KLineSystem.numerology: '数灵学',
  KLineSystem.heluo: '河洛理数',
  KLineSystem.western: '西洋占星',
  KLineSystem.qizheng: '七政四余',
  KLineSystem.vedic: '吠陀占星',
};

/// 入场卡（点击进全屏）。
class LifeKLineEntry extends StatelessWidget {
  const LifeKLineEntry({
    super.key,
    required this.system,
    required this.data,
    this.compact = false,
  });

  final KLineSystem system;
  final LifeKLineData data;
  final bool compact;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => _FullKLinePage(system: system, data: data),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: compact ? 0 : MjGrid.s4),
      child: GestureDetector(
        onTap: () => _open(context),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(MjGrid.s4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.3)),
            color: MjColors.goldBright.withValues(alpha: 0.04),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('⛶', style: TextStyle(fontSize: 22, color: MjColors.goldBright)),
                  const SizedBox(width: MjGrid.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LIFE K-LINE · 算法演示',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10,
                            letterSpacing: 2.4,
                            color: MjColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '人生 K 线',
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 17,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_systemLabel[system]} · 100 年流年 · 峰值 ${data.peak?.year ?? '—'}',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 11,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('全屏',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 13,
                              color: MjColors.goldBright)),
                      const SizedBox(width: 2),
                      Icon(Icons.chevron_right, size: 16, color: MjColors.goldBright),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s2),
              Text(
                kLifeKLineNotice,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10,
                  height: 1.5,
                  color: MjColors.textMuted.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 全屏页 ──────────────────────────────────────────────────

class _FullKLinePage extends StatefulWidget {
  const _FullKLinePage({required this.system, required this.data});

  final KLineSystem system;
  final LifeKLineData data;

  @override
  State<_FullKLinePage> createState() => _FullKLinePageState();
}

class _FullKLinePageState extends State<_FullKLinePage> {
  late int _picked;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().year;
    var idx = 0;
    for (var i = 0; i < widget.data.points.length; i++) {
      if (widget.data.points[i].year == now) {
        idx = i;
        break;
      }
    }
    _picked = idx;
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return Scaffold(
      backgroundColor: MjColors.inkDeepest,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── 顶栏 ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(MjGrid.s4, MjGrid.s3, MjGrid.s4, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  '人生 K 线',
                                  style: TextStyle(
                                    fontFamily: MjFont.sans,
                                    fontSize: 16,
                                    letterSpacing: 2.2,
                                    color: MjColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '算法演示',
                                  style: TextStyle(
                                    fontFamily: MjFont.sans,
                                    fontSize: 10.5,
                                    letterSpacing: 1,
                                    color: MjColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${data.title.replaceFirst(RegExp(r'^.*·\s*'), '')} · ${data.subtitle}',
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 12,
                                color: MjColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: MjColors.goldLine.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Icon(Icons.close, size: 16, color: MjColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── 顶部术数差异提示 ──
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(MjGrid.s4, MjGrid.s3, MjGrid.s4, 0),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.28)),
                    color: MjColors.goldBright.withValues(alpha: 0.055),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 14, color: MjColors.goldBright),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          kLifeKLineNotice,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 11,
                            height: 1.55,
                            color: MjColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── 图例 ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(MjGrid.s4, MjGrid.s3, MjGrid.s4, 0),
                  child: Row(
                    children: [
                      _legend(_up, '吉（涨）'),
                      const SizedBox(width: 14),
                      _legend(_down, '凶（跌）'),
                      const SizedBox(width: 14),
                      Container(width: 14, height: 2, color: MjColors.goldLine),
                      const SizedBox(width: 4),
                      Text('MA10',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11,
                              color: MjColors.textMuted)),
                      const Spacer(),
                      Text('拖动 / 点选查看年份',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10,
                              color: MjColors.textMuted)),
                    ],
                  ),
                ),
                const SizedBox(height: MjGrid.s2),

                // ── 图表 ──
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: MjGrid.s3),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final chartWidth = constraints.maxWidth;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => _pickFromX(d.localPosition.dx, chartWidth),
                          onHorizontalDragUpdate: (d) =>
                              _pickFromX(d.localPosition.dx, chartWidth),
                          child: CustomPaint(
                            painter: _KLinePainter(data: data, picked: _picked),
                            size: Size(constraints.maxWidth, constraints.maxHeight),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // ── 明细 ──
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(MjGrid.s4, MjGrid.s2, MjGrid.s4, MjGrid.s3),
                  padding: const EdgeInsets.all(MjGrid.s3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.2)),
                    color: MjColors.goldBright.withValues(alpha: 0.03),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _detailRow(data.points[_picked]),
                      const SizedBox(height: MjGrid.s2),
                      Text(
                        '峰值 ${data.peak?.year}（${data.peak?.age} 岁） · '
                        '谷底 ${data.valley?.year}（${data.valley?.age} 岁） · '
                        '百年均分 ${_fmtNum(data.avg)}。\n'
                        '${data.method}\n'
                        '仅为算法演示与文化研究，不构成任何预测。',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10.5,
                          height: 1.7,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _pickFromX(double dx, double width) {
    final plotW = math.max(1.0, width - _KLinePainter.mLeft - _KLinePainter.mRight);
    final step = plotW / widget.data.points.length;
    final i = (((dx - _KLinePainter.mLeft) / step).floor())
        .clamp(0, widget.data.points.length - 1)
        .toInt();
    if (i != _picked) setState(() => _picked = i);
  }

  Widget _legend(Color c, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, color: c),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted)),
        ],
      );

  Widget _detailRow(KLinePoint p) {
    final up = p.close >= p.open;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${p.year} 年 · ${p.age} 岁 · ${p.tag}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: MjColors.textPrimary,
          ),
        ),
        _ohlc('开', _fmtNum(p.open), null),
        _ohlc('高', _fmtNum(p.high), null),
        _ohlc('低', _fmtNum(p.low), null),
        _ohlc('收', _fmtNum(p.close), up ? _up : _down),
        Text(
          p.note,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12.5,
            color: MjColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _ohlc(String k, String v, Color? color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$k ',
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  color: MjColors.textMuted)),
          Text(v,
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  fontFeatures: MjFont.tabularNums,
                  color: color ?? MjColors.textSecondary)),
        ],
      );

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

// ── 蜡烛图画笔 ──────────────────────────────────────────────

class _KLinePainter extends CustomPainter {
  _KLinePainter({required this.data, required this.picked});

  final LifeKLineData data;
  final int picked;

  /// 固定像素边距：不随屏幕高度拉伸，避免字体与蜡烛比例失真。
  static const double mLeft = 34;
  static const double mRight = 12;
  static const double mTop = 16;
  static const double mBottom = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = math.max(1.0, size.width - mLeft - mRight);
    final plotH = math.max(1.0, size.height - mTop - mBottom);
    final points = data.points;
    if (points.isEmpty) return;
    final step = plotW / points.length;

    // 指数 5–95，50 为正中轴；与引擎口径「50 为平、15–95 封顶」一致。
    double x(int i) => mLeft + (i + 0.5) * step;
    double y(double v) => mTop + ((95 - v) / 90) * plotH;

    // 网格与 Y 轴刻度
    final gridPaint = Paint()
      ..color = MjColors.goldLine.withValues(alpha: 0.12)
      ..strokeWidth = 0.6;
    final centerGrid = Paint()
      ..color = MjColors.goldLine.withValues(alpha: 0.34)
      ..strokeWidth = 0.8;
    for (final v in const [10.0, 30.0, 50.0, 70.0, 90.0]) {
      final yy = y(v);
      canvas.drawLine(
        Offset(mLeft, yy),
        Offset(size.width - mRight, yy),
        v == 50 ? centerGrid : gridPaint,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: v == 50 ? '50 平' : v.toInt().toString(),
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 9,
            color: v == 50 ? MjColors.textSecondary : MjColors.textMuted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(mLeft - 4 - tp.width, yy - tp.height / 2));
    }

    // 岁数刻度：1 / 20 / 40 / 60 / 80 / 100 岁
    for (final i in [0, 19, 39, 59, 79, 99]) {
      if (i >= points.length) continue;
      final p = points[i];
      final tp = TextPainter(
        text: TextSpan(
          text: '${p.age}岁',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 9,
            color: MjColors.textMuted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (x(i) - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(tx, size.height - mBottom + 8));
    }

    // 蜡烛：影线 + 实体（较之前收窄，宽屏设上限，避免蜡烛显得笨重）
    final bodyW = (step * 0.46).clamp(1.1, 4.8);
    final wickW = (step * 0.16).clamp(0.7, 1.2);
    final upWick = Paint()
      ..color = _up
      ..strokeWidth = wickW
      ..strokeCap = StrokeCap.round;
    final downWick = Paint()
      ..color = _down
      ..strokeWidth = wickW
      ..strokeCap = StrokeCap.round;
    final upBody = Paint()..color = _up;
    final downBody = Paint()..color = _down;

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final up = p.close >= p.open;
      final cx = x(i);
      canvas.drawLine(
        Offset(cx, y(p.high)),
        Offset(cx, y(p.low)),
        up ? upWick : downWick,
      );
      final top = y(math.max(p.open, p.close));
      final bottom = y(math.min(p.open, p.close));
      final h = math.max(1.1, bottom - top);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - bodyW / 2, top, bodyW, h),
          const Radius.circular(0.8),
        ),
        up ? upBody : downBody,
      );
    }

    // MA10
    final ma = Path();
    for (var i = 9; i < points.length; i++) {
      var sum = 0.0;
      for (var k = i - 9; k <= i; k++) {
        sum += points[k].close;
      }
      final px = x(i);
      final py = y(sum / 10);
      if (i == 9) {
        ma.moveTo(px, py);
      } else {
        ma.lineTo(px, py);
      }
    }
    canvas.drawPath(
      ma,
      Paint()
        ..color = MjColors.goldLine.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round,
    );

    // 峰值 ★
    final peak = data.peak;
    if (peak != null) {
      final idx = points.indexOf(peak);
      if (idx >= 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '★',
            style: TextStyle(fontSize: 11, color: MjColors.goldBright),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final px = (x(idx) - tp.width / 2).clamp(0.0, size.width - tp.width);
        final py = math.max(0.0, y(peak.high) - tp.height - 3);
        tp.paint(canvas, Offset(px, py));
      }
    }

    // 选中年：虚线 + 圆点
    final idx = picked.clamp(0, points.length - 1).toInt();
    final cur = points[idx];
    final dashPaint = Paint()
      ..color = MjColors.textSecondary.withValues(alpha: 0.5)
      ..strokeWidth = 0.8;
    for (var yy = mTop; yy < size.height - mBottom; yy += 7) {
      canvas.drawLine(
        Offset(x(idx), yy),
        Offset(x(idx), math.min(yy + 4, size.height - mBottom)),
        dashPaint,
      );
    }
    canvas.drawCircle(
      Offset(x(idx), y(cur.close)),
      3.0,
      Paint()
        ..color = cur.close >= cur.open ? _up : _down
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _KLinePainter old) =>
      old.data != data || old.picked != picked;
}