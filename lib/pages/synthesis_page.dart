/// 综合页「人生五问」详情页。
///
/// 五问（天赋脑图 / 命理体检 / 命定三人 / 前世剧场 / 旺运地图）共用一套版式：
/// Hero → 分数条 → 九宫方位（仅旺运）→ 阶段幕 → 段落 → 提醒 → 依据 → 免责。
///
/// 内容全部由 `engine/synthesis.dart` 本地推导，离线可用；
/// 每条结论都带证据（哪一宫、哪颗星、什么亮度），不做无来源断言。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/synthesis.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import '../state/copy_text.dart';

String composeSynthesisText(SynthesisReport r) {
  final buf = StringBuffer()
    ..writeln('【人生五问 · ${r.kind.label}】')
    ..writeln(r.title)
    ..writeln(r.headline)
    ..writeln()
    ..writeln(r.summary);
  if (r.aside != null && r.aside!.trim().isNotEmpty) {
    buf
      ..writeln()
      ..writeln(r.aside);
  }
  if (r.facets.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('维度：');
    for (final f in r.facets) {
      buf.writeln('· ${f.label} ${f.score} · ${f.grade} — ${f.evidence}');
    }
  }
  if (r.directions.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('方位：');
    for (final d in r.directions) {
      buf.writeln(
        '· ${d.gua} ${d.dir} ${d.star} ${d.score} · ${d.auspicious ? '吉' : '慎'} — ${d.usage}',
      );
    }
  }
  if (r.chapters.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('阶段：');
    for (final c in r.chapters) {
      buf.writeln('· ${c.no} ${c.title}（${c.range}）');
      buf.writeln(c.body);
    }
  }
  if (r.blocks.isNotEmpty) {
    buf.writeln();
    for (final b in r.blocks) {
      buf
        ..writeln(b.title)
        ..writeln(b.body)
        ..writeln();
    }
  }
  if (r.flags.isNotEmpty) {
    buf.writeln('需要留意：');
    for (final f in r.flags) {
      buf.writeln('· $f');
    }
  }
  if (r.basis.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('推导依据：');
    for (final b in r.basis) {
      buf.writeln('· $b');
    }
  }
  buf
    ..writeln()
    ..writeln(r.caveat);
  return buf.toString().trim();
}

class SynthesisPage extends StatefulWidget {
  const SynthesisPage({super.key, required this.kind, required this.birth});

  final SynthKind kind;
  final BirthInfo birth;

  @override
  State<SynthesisPage> createState() => _SynthesisPageState();
}

class _SynthesisPageState extends State<SynthesisPage> {
  SynthesisReport? _report;
  String? _error;
  bool _ready = false;
  final Map<String, GlobalKey> _anchors = {
    'hero': GlobalKey(),
    'facets': GlobalKey(),
    'atlas': GlobalKey(),
    'chapters': GlobalKey(),
    'blocks': GlobalKey(),
    'flags': GlobalKey(),
    'basis': GlobalKey(),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _compute();
  }

  void _compute() {
    try {
      final state = AppScope.read(context);
      final ziwei = generateChart(
        widget.birth,
        lunar: state.lunar,
        now: DateTime.now(),
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      BaziChart? bazi;
      try {
        bazi = BaziEngine.build(
          widget.birth,
          lunar: state.lunar,
          now: DateTime.now(),
        );
      } catch (_) {
        bazi = null;
      }
      setState(() {
        _report = buildSynthesis(kind: widget.kind, ziwei: ziwei, bazi: bazi);
        _error = null;
      });
    } catch (e) {
      setState(() => _error = '起盘失败：$e');
    }
  }

  double get _scale =>
      AppScope.maybeOf(context)?.readingFontScale ?? 1.0;

  bool get _eyeCare => AppScope.maybeOf(context)?.eyeCareMode ?? false;

  Color get _bodyColor =>
      _eyeCare ? MjColors.eyeCareInk : MjColors.textSecondary;

  Color get _titleColor =>
      _eyeCare ? MjColors.eyeCareInk : MjColors.textPrimary;

  void _haptic() {
    final state = AppScope.maybeRead(context);
    if (state != null) {
      state.triggerHaptic();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _nudgeScale(int direction) async {
    final state = AppScope.maybeRead(context);
    if (state == null) return;
    _haptic();
    await state.nudgeReadingFontScale(direction);
  }

  Future<void> _toggleEyeCare() async {
    final state = AppScope.maybeRead(context);
    if (state == null) return;
    _haptic();
    await state.toggleEyeCareMode();
  }

  Future<void> _copyText(String text, String ok) async {
    _haptic();
    await copyToClipboard(text);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok,
            style: const TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _copyThis() async {
    final r = _report;
    if (r == null) return;
    await _copyText(composeSynthesisText(r), '已复制本篇结论');
  }

  Future<void> _copyAll() async {
    final state = AppScope.read(context);
    try {
      final ziwei = generateChart(
        widget.birth,
        lunar: state.lunar,
        now: DateTime.now(),
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      BaziChart? bazi;
      try {
        bazi = BaziEngine.build(
          widget.birth,
          lunar: state.lunar,
          now: DateTime.now(),
        );
      } catch (_) {
        bazi = null;
      }
      final parts = <String>[];
      for (final kind in SynthKind.values) {
        parts.add(
          composeSynthesisText(
            buildSynthesis(kind: kind, ziwei: ziwei, bazi: bazi),
          ),
        );
      }
      await _copyText(parts.join('\n\n────────\n\n'), '已复制五问全部结论');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('全部结论暂时无法整理：$e')),
      );
    }
  }

  void _openKind(SynthKind kind) {
    if (kind == widget.kind) return;
    _haptic();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SynthesisPage(kind: kind, birth: widget.birth),
      ),
    );
  }

  void _jump(String id) {
    _haptic();
    final ctx = _anchors[id]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: MjMotion.panel,
      alignment: 0.08,
      curve: MjMotion.softOut,
    );
  }

  Widget _anchorBar(SynthesisReport r) {
    Widget chip(String label, VoidCallback onTap, {bool active = false}) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            border: Border.all(
              color: active
                  ? MjColors.goldLine.withValues(alpha: 0.55)
                  : MjColors.goldLine.withValues(alpha: 0.2),
            ),
            color: active ? MjColors.goldBright.withValues(alpha: 0.14) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? MjColors.goldBright : MjColors.textSecondary,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '五问快捷切换',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final kind in SynthKind.values) ...[
                chip(kind.label, () => _openKind(kind), active: kind == widget.kind),
                const SizedBox(width: MjGrid.s2),
              ],
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              chip('总览', () => _jump('hero')),
              const SizedBox(width: MjGrid.s2),
              if (r.facets.isNotEmpty) ...[
                chip('分数', () => _jump('facets')),
                const SizedBox(width: MjGrid.s2),
              ],
              if (r.directions.isNotEmpty) ...[
                chip('方位', () => _jump('atlas')),
                const SizedBox(width: MjGrid.s2),
              ],
              if (r.chapters.isNotEmpty) ...[
                chip('阶段', () => _jump('chapters')),
                const SizedBox(width: MjGrid.s2),
              ],
              if (r.blocks.isNotEmpty) ...[
                chip('段落', () => _jump('blocks')),
                const SizedBox(width: MjGrid.s2),
              ],
              if (r.flags.isNotEmpty) ...[
                chip('提醒', () => _jump('flags')),
                const SizedBox(width: MjGrid.s2),
              ],
              chip('依据', () => _jump('basis')),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        Wrap(
          spacing: MjGrid.s2,
          runSpacing: MjGrid.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              key: const ValueKey('synth-copy-this'),
              onPressed: _copyThis,
              icon: const Icon(Icons.copy_rounded, size: 15),
              label: const Text('复制本篇'),
              style: TextButton.styleFrom(foregroundColor: MjColors.goldBright),
            ),
            TextButton.icon(
              key: const ValueKey('synth-copy-all'),
              onPressed: _copyAll,
              icon: const Icon(Icons.copy_all_rounded, size: 15),
              label: const Text('复制全部结论'),
              style: TextButton.styleFrom(foregroundColor: MjColors.goldBright),
            ),
            IconButton(
              tooltip: '缩小字号',
              onPressed: () => _nudgeScale(-1),
              icon: Icon(Icons.text_decrease_rounded,
                  size: 18, color: MjColors.textSecondary),
            ),
            Text(
              '${(_scale * 100).round()}%',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
            IconButton(
              tooltip: '放大字号',
              onPressed: () => _nudgeScale(1),
              icon: Icon(Icons.text_increase_rounded,
                  size: 18, color: MjColors.textSecondary),
            ),
            IconButton(
              tooltip: _eyeCare ? '关闭护眼' : '打开护眼',
              onPressed: _toggleEyeCare,
              icon: Icon(
                Icons.menu_book_rounded,
                size: 18,
                color: _eyeCare ? MjColors.goldBright : MjColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    final paper = _eyeCare ? MjColors.eyeCarePaper : null;
    return MjPageShell(
      title: widget.kind.label,
      subtitle: widget.kind.en,
      child: r == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: MjGrid.s10),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else
                  MjEmptyView(
                    message: '这份资料起不了盘',
                    hint: '$_error\n换一套出生资料，或重新填写出生地经度后再试。',
                  ),
              ],
            )
          : ColoredBox(
              color: paper ?? Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _anchorBar(r),
                  const SizedBox(height: MjGrid.s4),
                  KeyedSubtree(key: _anchors['hero'], child: _hero(r)),
                  const SizedBox(height: MjGrid.s6),
                  if (r.facets.isNotEmpty) ...[
                    KeyedSubtree(key: _anchors['facets'], child: _facets(r.facets)),
                    const SizedBox(height: MjGrid.s6),
                  ],
                  if (r.directions.isNotEmpty) ...[
                    KeyedSubtree(key: _anchors['atlas'], child: _atlasGrid(r)),
                    const SizedBox(height: MjGrid.s6),
                  ],
                  if (r.chapters.isNotEmpty) ...[
                    KeyedSubtree(
                      key: _anchors['chapters'],
                      child: _chapters(r.chapters),
                    ),
                    const SizedBox(height: MjGrid.s6),
                  ],
                  if (r.blocks.isNotEmpty)
                    KeyedSubtree(
                      key: _anchors['blocks'],
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final b in r.blocks) ...[
                            _block(b),
                            const SizedBox(height: MjGrid.s3),
                          ],
                        ],
                      ),
                    ),
                  if (r.flags.isNotEmpty) ...[
                    const SizedBox(height: MjGrid.s3),
                    KeyedSubtree(key: _anchors['flags'], child: _flags(r.flags)),
                  ],
                  const SizedBox(height: MjGrid.s6),
                  KeyedSubtree(key: _anchors['basis'], child: _basis(r)),
                  const SizedBox(height: MjGrid.s4),
                  MjDisclaimer(r.caveat),
                  const SizedBox(height: MjGrid.s8),
                ],
              ),
            ),
    );
  }

  // ── Hero ──────────────────────────────────────────────
  Widget _hero(SynthesisReport r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          r.kicker,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            letterSpacing: 2.2,
            color: MjColors.goldBright.withValues(alpha: 0.82),
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        Text.rich(
          TextSpan(
            text: r.title,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 30 * _scale,
              height: 1.25,
              color: _titleColor,
            ),
            children: const [],
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        Text(
          r.headline,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 16 * _scale,
            height: 1.5,
            color: MjColors.goldLine,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        Text(
          r.summary,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13 * _scale,
            height: 1.8,
            color: _bodyColor,
          ),
        ),
        if (r.aside != null) ...[
          const SizedBox(height: MjGrid.s3),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: MjGrid.s3,
              vertical: MjGrid.s2,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.18),
              ),
            ),
            child: Text(
              r.aside!,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12 * _scale,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ── 分数条 ────────────────────────────────────────────
  Widget _facets(List<SynthFacet> facets) {
    return MjPaperCard(
      padding: const EdgeInsets.fromLTRB(
        MjGrid.s5,
        MjGrid.s4,
        MjGrid.s5,
        MjGrid.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final f in facets) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: MjGrid.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        f.label,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 16 * _scale,
                          color: _titleColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        f.en,
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 8.5,
                          letterSpacing: 1.2,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${f.score}',
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 14,
                          color: MjColors.goldBright,
                          fontFeatures: MjFont.tabularNums,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        f.grade,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Stack(
                      children: [
                        Container(
                          height: 4,
                          color: MjColors.goldLine.withValues(alpha: 0.12),
                        ),
                        FractionallySizedBox(
                          widthFactor: (f.score / 100).clamp(0.02, 1.0),
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  MjColors.goldLine.withValues(alpha: 0.55),
                                  MjColors.goldBright,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (f.evidence.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      f.evidence,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11 * _scale,
                        height: 1.6,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                  if (f.note != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      f.note!,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        height: 1.6,
                        color: MjColors.amber.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── 九宫方位 ──────────────────────────────────────────
  Widget _atlasGrid(SynthesisReport r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const MjSectionTitle(index: '方位', title: '九宫吉凶'),
        const SizedBox(height: MjGrid.s3),
        MjPaperCard(
          padding: const EdgeInsets.all(MjGrid.s3),
          child: Column(
            children: [
              for (var row = 0; row < 3; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      for (var col = 0; col < 3; col++) ...[
                        Expanded(
                          child: row == 1 && col == 1
                              ? _centerCell(r)
                              : _dirCell(r.directions.firstWhere(
                                  (d) => d.cell.row == row && d.cell.col == col,
                                  orElse: () => r.directions.first,
                                )),
                        ),
                        if (col != 2) const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: MjGrid.s2),
              Row(
                children: [
                  _legendDot(MjColors.jade, '吉方'),
                  const SizedBox(width: MjGrid.s4),
                  _legendDot(MjColors.error, '凶方（以凶压凶）'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _centerCell(SynthesisReport r) {
    final gua = r.facets.isNotEmpty ? r.facets.first : null;
    return Container(
      height: 96,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.inkRaised,
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            gua?.grade.split(' · ').first ?? '命卦',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 15,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            gua?.grade.split(' · ').last ?? '',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dirCell(SynthDirection d) {
    final color = d.auspicious ? MjColors.jade : MjColors.error;
    return Container(
      height: 96,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: color.withValues(alpha: 0.06),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                d.gua,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                d.dir,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 9.5,
                  color: MjColors.textMuted,
                ),
              ),
              const Spacer(),
              Text(
                '${d.score}',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 11,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            d.star,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: Text(
              d.usage,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 8.5,
                height: 1.35,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color c, String label) => Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10,
              color: MjColors.textMuted,
            ),
          ),
        ],
      );

  // ── 幕 / 窗口 ─────────────────────────────────────────
  Widget _chapters(List<SynthChapter> chapters) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const MjSectionTitle(index: '阶段', title: '逐幕展开'),
        const SizedBox(height: MjGrid.s3),
        for (var i = 0; i < chapters.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == chapters.length - 1 ? 0 : MjGrid.s3,
            ),
            child: MjPaperCard(
              padding: const EdgeInsets.fromLTRB(
                MjGrid.s4,
                MjGrid.s4,
                MjGrid.s4,
                MjGrid.s4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        chapters[i].no,
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 10,
                          letterSpacing: 1.4,
                          color: MjColors.goldLine,
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      Expanded(
                        child: Text(
                          chapters[i].title,
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 16 * _scale,
                            color: _titleColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      Text(
                        chapters[i].range,
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 10.5,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: (chapters[i].weight / 100).clamp(0.05, 1.0),
                      minHeight: 3,
                      backgroundColor:
                          MjColors.goldLine.withValues(alpha: 0.12),
                      valueColor: AlwaysStoppedAnimation(MjColors.goldLine),
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  Text(
                    chapters[i].body,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13 * _scale,
                      height: 1.85,
                      color: _bodyColor,
                    ),
                  ),
                  if (chapters[i].tags.isNotEmpty) ...[
                    const SizedBox(height: MjGrid.s3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in chapters[i].tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color:
                                    MjColors.goldLine.withValues(alpha: 0.24),
                              ),
                            ),
                            child: Text(
                              t,
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 9.5,
                                color: MjColors.textMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ── 段落 ──────────────────────────────────────────────
  Widget _block(SynthBlock b) {
    return MjPaperCard(
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            b.title,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 14.5 * _scale,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            b.body,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5 * _scale,
              height: 1.85,
              color: _bodyColor,
            ),
          ),
        ],
      ),
    );
  }

  // ── 提醒 ──────────────────────────────────────────────
  Widget _flags(List<String> flags) {
    return Container(
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.amber.withValues(alpha: 0.06),
        border: Border.all(color: MjColors.amber.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_outlined, size: 14, color: MjColors.amber),
              const SizedBox(width: 6),
              Text(
                '需要留意',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 13,
                  color: MjColors.amber.withValues(alpha: 0.95),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          for (final f in flags)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '·',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.amber.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      f,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                      fontSize: 12 * _scale,
                      height: 1.75,
                      color: _bodyColor,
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

  // ── 依据 ──────────────────────────────────────────────
  Widget _basis(SynthesisReport r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '推导依据',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 10.5,
            letterSpacing: 1.4,
            color: MjColors.textMuted.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(height: 6),
        for (final b in r.basis)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              '· $b',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5 * _scale,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
          ),
      ],
    );
  }
}
