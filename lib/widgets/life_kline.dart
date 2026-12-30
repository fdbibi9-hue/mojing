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
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/iztro/constants.dart' show kEarthlyBranches, kHeavenlyStems;
import '../engine/lifekline.dart';
import '../engine/types.dart';
import '../state/app_state.dart';

Color get _up => MjColors.chartUp;
Color get _down => MjColors.chartDown;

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

/// 公元年 → 干支（以公元 4 年为甲子，与引擎口径一致）。
String lifeKLineGanzhi(int year) {
  final i = ((year - 4) % 60 + 60) % 60;
  return '${kHeavenlyStems[i % 10]}${kEarthlyBranches[i % 12]}';
}

String lifeKLineFmt(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

/// 按收盘分排出高峰 / 蓄势年份。同分时取更早的年份，结果稳定可复现。
List<KLinePoint> rankLifeKLineYears(
  LifeKLineData data, {
  required bool peaks,
  int take = 3,
}) {
  final ranked = [...data.points]..sort((a, b) {
      final byScore = peaks ? b.close.compareTo(a.close) : a.close.compareTo(b.close);
      if (byScore != 0) return byScore;
      return a.year.compareTo(b.year);
    });
  final out = <KLinePoint>[];
  for (final p in ranked) {
    if (out.any((e) => e.year == p.year)) continue;
    out.add(p);
    if (out.length >= take) break;
  }
  return out;
}

KLinePoint? lifeKLinePointOfYear(LifeKLineData data, int year) {
  for (final p in data.points) {
    if (p.year == year) return p;
  }
  return null;
}

/// 实岁：按公历生日是否已过计算；资料不全时退回虚岁减一。
int lifeKLineShiSui(BirthInfo? birth, KLinePoint point, [DateTime? now]) {
  final t = now ?? DateTime.now();
  if (birth == null) return math.max(0, point.age - 1);
  var age = t.year - birth.year;
  if (t.month < birth.month ||
      (t.month == birth.month && t.day < birth.day)) {
    age -= 1;
  }
  return math.max(0, age);
}

/// 该年所处阶段的本地解读提示（算法演示口径，不是预言）。
String lifeKLineStageHint(KLinePoint p, LifeKLineData data) {
  final vsAvg = p.close - data.avg;
  final trend = p.close >= p.open ? '年内收涨' : '年内收跌';
  final band = p.close >= 70
      ? '处在人生高峰带，宜把积累兑现成可见成果'
      : p.close >= 55
          ? '处在上行带，适合稳步推进计划'
          : p.close >= 45
              ? '处在平稳带，宜守成并补齐短板'
              : '处在蓄势带，宜稳守节奏、少做冒进决定';
  final rel = vsAvg >= 4
      ? '明显高于百年均分'
      : vsAvg <= -4
          ? '低于百年均分'
          : '接近百年均分';
  return '${p.year} 年 · 虚岁 ${p.age} · ${lifeKLineGanzhi(p.year)} · ${p.tag}。'
      '运势收盘 ${lifeKLineFmt(p.close)}（开 ${lifeKLineFmt(p.open)} / '
      '高 ${lifeKLineFmt(p.high)} / 低 ${lifeKLineFmt(p.low)}），$trend，$rel。'
      '$band。${p.note}';
}

/// 纯文本摘要：峰值年、低谷年与当前阶段，供一键复制。
String composeLifeKLineSummary(
  LifeKLineData data, {
  BirthInfo? birth,
  int? currentYear,
}) {
  final nowYear = currentYear ?? DateTime.now().year;
  final peaks = rankLifeKLineYears(data, peaks: true);
  final troughs = rankLifeKLineYears(data, peaks: false);
  final current = lifeKLinePointOfYear(data, nowYear);
  final buf = StringBuffer()
    ..writeln('【人生 K 线摘要 · ${data.title}】')
    ..writeln(data.subtitle)
    ..writeln()
    ..writeln('人生高峰 TOP3：');
  for (var i = 0; i < peaks.length; i++) {
    final p = peaks[i];
    buf.writeln(
      '${i + 1}. ${p.year} 年 · 虚岁 ${p.age} · ${lifeKLineGanzhi(p.year)} · '
      '收盘 ${lifeKLineFmt(p.close)} · ${p.tag}',
    );
  }
  buf
    ..writeln()
    ..writeln('需稳守 / 蓄势 TOP3：');
  for (var i = 0; i < troughs.length; i++) {
    final p = troughs[i];
    buf.writeln(
      '${i + 1}. ${p.year} 年 · 虚岁 ${p.age} · ${lifeKLineGanzhi(p.year)} · '
      '收盘 ${lifeKLineFmt(p.close)} · ${p.tag}',
    );
  }
  buf.writeln();
  if (current != null) {
    final shi = lifeKLineShiSui(birth, current);
    buf
      ..writeln(
        '当前阶段：${current.year} 年 · 虚岁 ${current.age} · 实岁 $shi · '
        '${lifeKLineGanzhi(current.year)} · ${current.tag}',
      )
      ..writeln(lifeKLineStageHint(current, data));
  } else {
    buf.writeln('当前年份不在这张百年 K 线范围内。');
  }
  buf
    ..writeln()
    ..writeln(data.summary)
    ..writeln('仅为算法演示与文化研究，不构成任何预测。');
  return buf.toString().trim();
}

void _klineHaptic(BuildContext context) {
  final state = AppScope.maybeRead(context);
  if (state != null) {
    state.triggerHaptic();
  } else {
    HapticFeedback.lightImpact();
  }
}

/// 关键年份速览：高峰 TOP3、蓄势 TOP3、当前岁数定位与摘要复制。
class LifeKLineHighlightsCard extends StatelessWidget {
  const LifeKLineHighlightsCard({
    super.key,
    required this.data,
    required this.selectedYear,
    required this.onSelectYear,
    this.birth,
  });

  final LifeKLineData data;
  final int? selectedYear;
  final ValueChanged<int> onSelectYear;
  final BirthInfo? birth;

  Future<void> _copy(BuildContext context) async {
    _klineHaptic(context);
    await Clipboard.setData(
      ClipboardData(text: composeLifeKLineSummary(data, birth: birth)),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制人生 K 线摘要',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final peaks = rankLifeKLineYears(data, peaks: true);
    final troughs = rankLifeKLineYears(data, peaks: false);
    final nowYear = DateTime.now().year;
    final current = lifeKLinePointOfYear(data, nowYear);
    final selected = selectedYear == null
        ? current
        : lifeKLinePointOfYear(data, selectedYear!);

    return RepaintBoundary(
      child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: MjGrid.s3),
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.28)),
        color: MjColors.goldBright.withValues(alpha: 0.04),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '关键年份速览',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('kline-copy-summary'),
                onPressed: () => _copy(context),
                icon: const Icon(Icons.copy_all_rounded, size: 15),
                label: const Text('复制人生 K 线摘要'),
                style: TextButton.styleFrom(
                  foregroundColor: MjColors.goldBright,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '从已生成的百年走势里抽出高峰与蓄势年。点任意年份，同步选中 K 线对应年度。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              height: 1.6,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          _yearGroup(
            context,
            title: '人生高峰 TOP3',
            points: peaks,
            accent: _up,
          ),
          const SizedBox(height: MjGrid.s3),
          _yearGroup(
            context,
            title: '需稳守 / 蓄势 TOP3',
            points: troughs,
            accent: _down,
          ),
          const SizedBox(height: MjGrid.s3),
          if (current != null)
            _currentBanner(context, current)
          else
            Text(
              '当前年份不在这张百年 K 线范围内。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
          if (selected != null) ...[
            const SizedBox(height: MjGrid.s3),
            Container(
              key: const ValueKey('kline-selected-year'),
              width: double.infinity,
              padding: const EdgeInsets.all(MjGrid.s3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MjColors.goldBright.withValues(alpha: 0.45),
                ),
                color: MjColors.goldBright.withValues(alpha: 0.08),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '已选 ${selected.year} 年 · 运势 ${lifeKLineFmt(selected.close)} · '
                    '${lifeKLineGanzhi(selected.year)} · ${selected.tag}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: MjColors.goldBright,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lifeKLineStageHint(selected, data),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      height: 1.7,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }

  Widget _yearGroup(
    BuildContext context, {
    required String title,
    required List<KLinePoint> points,
    required Color accent,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        Wrap(
          spacing: MjGrid.s2,
          runSpacing: MjGrid.s2,
          children: [
            for (final p in points)
              GestureDetector(
                onTap: () {
                  _klineHaptic(context);
                  onSelectYear(p.year);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selectedYear == p.year
                          ? accent.withValues(alpha: 0.8)
                          : MjColors.goldLine.withValues(alpha: 0.22),
                    ),
                    color: selectedYear == p.year
                        ? accent.withValues(alpha: 0.16)
                        : null,
                  ),
                  child: Text(
                    '${p.year} · ${lifeKLineFmt(p.close)}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      fontWeight: selectedYear == p.year
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: selectedYear == p.year
                          ? MjColors.textPrimary
                          : MjColors.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _currentBanner(BuildContext context, KLinePoint current) {
    final shi = lifeKLineShiSui(birth, current);
    final active = selectedYear == current.year;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MjGrid.s3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active
              ? MjColors.goldBright.withValues(alpha: 0.5)
              : MjColors.goldLine.withValues(alpha: 0.22),
        ),
        color: MjColors.goldBright.withValues(alpha: active ? 0.1 : 0.03),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '当前 ${current.year} 年 · 虚岁 ${current.age} · 实岁 $shi · '
              '${lifeKLineGanzhi(current.year)}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                height: 1.5,
                color: MjColors.textPrimary,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('kline-locate-current'),
            onPressed: () {
              _klineHaptic(context);
              onSelectYear(current.year);
            },
            style: TextButton.styleFrom(
              foregroundColor: MjColors.goldBright,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('一键定位'),
          ),
        ],
      ),
    );
  }
}

/// 入场卡（点击进全屏）。
class LifeKLineEntry extends StatefulWidget {
  const LifeKLineEntry({
    super.key,
    required this.system,
    required this.data,
    this.compact = false,
    this.selectedYear,
    this.onYearSelected,
  });

  final KLineSystem system;
  final LifeKLineData data;
  final bool compact;
  final int? selectedYear;
  final ValueChanged<int>? onYearSelected;

  @override
  State<LifeKLineEntry> createState() => _LifeKLineEntryState();
}

class _LifeKLineEntryState extends State<LifeKLineEntry> {
  late int _pickedYear;

  @override
  void initState() {
    super.initState();
    _pickedYear = widget.selectedYear ?? DateTime.now().year;
  }

  @override
  void didUpdateWidget(covariant LifeKLineEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedYear != null &&
        widget.selectedYear != oldWidget.selectedYear) {
      _pickedYear = widget.selectedYear!;
    }
    if (oldWidget.data != widget.data) {
      _pickedYear = widget.selectedYear ?? DateTime.now().year;
    }
  }

  Future<void> _open(BuildContext context) async {
    _klineHaptic(context);
    final year = await Navigator.of(context).push<int>(
      PageRouteBuilder<int>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => _FullKLinePage(
          system: widget.system,
          data: widget.data,
          initialYear: widget.selectedYear ?? _pickedYear,
        ),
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
    if (!mounted || year == null) return;
    setState(() => _pickedYear = year);
    widget.onYearSelected?.call(year);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final system = widget.system;
    final selected = lifeKLinePointOfYear(
      data,
      widget.selectedYear ?? _pickedYear,
    );
    return RepaintBoundary(
      child: Padding(
      padding: EdgeInsets.only(top: widget.compact ? 0 : MjGrid.s4),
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
                          selected == null
                              ? '${_systemLabel[system]} · 100 年流年 · 峰值 ${data.peak?.year ?? '—'}'
                              : '${_systemLabel[system]} · 已选 ${selected.year} 年 · 收盘 ${lifeKLineFmt(selected.close)} · ${lifeKLineGanzhi(selected.year)}',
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
      ),
    );
  }
}

// ── 全屏页 ──────────────────────────────────────────────────

class _FullKLinePage extends StatefulWidget {
  const _FullKLinePage({
    required this.system,
    required this.data,
    this.initialYear,
  });

  final KLineSystem system;
  final LifeKLineData data;
  final int? initialYear;

  @override
  State<_FullKLinePage> createState() => _FullKLinePageState();
}

class _FullKLinePageState extends State<_FullKLinePage> {
  late int _picked;

  @override
  void initState() {
    super.initState();
    final target = widget.initialYear ?? DateTime.now().year;
    var idx = 0;
    for (var i = 0; i < widget.data.points.length; i++) {
      if (widget.data.points[i].year == target) {
        idx = i;
        break;
      }
    }
    _picked = idx;
  }

  void _close() {
    final points = widget.data.points;
    final year = points.isEmpty
        ? null
        : points[_picked.clamp(0, points.length - 1)].year;
    Navigator.of(context).pop(year);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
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
                        onTap: _close,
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
    ),
    );
  }

  void _pickFromX(double dx, double width) {
    final plotW = math.max(1.0, width - _KLinePainter.mLeft - _KLinePainter.mRight);
    final step = plotW / widget.data.points.length;
    final i = (((dx - _KLinePainter.mLeft) / step).floor())
        .clamp(0, widget.data.points.length - 1)
        .toInt();
    if (i != _picked) {
      _klineHaptic(context);
      setState(() => _picked = i);
    }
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
          '${p.year} 年 · ${p.age} 岁 · ${lifeKLineGanzhi(p.year)} · ${p.tag}',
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
        Text(
          lifeKLineStageHint(p, widget.data),
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11.5,
            height: 1.55,
            color: MjColors.textSecondary,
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