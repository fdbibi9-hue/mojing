/// 逐门术数页共用骨架：五种卷首样式 + 统一页面外壳。
///
/// 各门仍保留独立页面类与路由，卷首视觉与原先逐文件复制的版本一致。
library;

import 'package:flutter/material.dart';

import '../../data/method_style.dart';
import '../../design/tokens.dart';
import '../../engine/shushu/registry.dart';
import '../../engine/types.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/surface.dart';
import '../shushu_workbench_page.dart';

enum MjMethodHeaderKind { folio, sealRoll, arcBanner, atlas, tablet }

/// 跨术数跳转时传递的初始参数作用域（避免改动 45 门独立页面壳子）。
class MjMethodPrefill {
  const MjMethodPrefill({
    this.initialBirth,
    this.initialMoment,
    this.initialHourBranch,
    this.initialQuestion,
    this.autoCast = false,
  });

  final BirthInfo? initialBirth;
  final DateTime? initialMoment;
  final int? initialHourBranch;
  final String? initialQuestion;
  final bool autoCast;
}

class MjMethodPrefillScope extends InheritedWidget {
  const MjMethodPrefillScope({
    super.key,
    required this.prefill,
    required super.child,
  });

  final MjMethodPrefill prefill;

  static MjMethodPrefill? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MjMethodPrefillScope>()?.prefill;

  @override
  bool updateShouldNotify(MjMethodPrefillScope oldWidget) =>
      oldWidget.prefill != prefill;
}

/// 一门术数的独立入口页：卷首 + 嵌入工作台。
class MjMethodPage extends StatelessWidget {
  const MjMethodPage({
    super.key,
    required this.id,
    required this.fallbackName,
    required this.no,
    required this.header,
    this.trial,
  });

  final String id;
  final String fallbackName;
  final int no;
  final MjMethodHeaderKind header;
  final String? trial;

  @override
  Widget build(BuildContext context) {
    final def = shushuById(id);
    final st = methodStyleOf(id);
    final name = def?.name ?? fallbackName;
    final cat = def?.category ?? '术数';
    final brief = def?.brief ?? '';
    final headerWidget = switch (header) {
      MjMethodHeaderKind.folio =>
        MjFolioHeader(no: no, name: name, cat: cat, brief: brief, st: st),
      MjMethodHeaderKind.sealRoll =>
        MjSealRollHeader(no: no, name: name, cat: cat, brief: brief, st: st),
      MjMethodHeaderKind.arcBanner =>
        MjArcBannerHeader(no: no, name: name, cat: cat, brief: brief, st: st),
      MjMethodHeaderKind.atlas =>
        MjAtlasHeader(no: no, name: name, cat: cat, brief: brief, st: st),
      MjMethodHeaderKind.tablet =>
        MjTabletHeader(no: no, name: name, cat: cat, brief: brief, st: st),
    };
    return Scaffold(
      backgroundColor: MjColors.inkBase,
      body: MjAmbientBackdrop(
        glass: true,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              headerWidget,
              Expanded(
                child: Builder(
                  builder: (ctx) {
                    final prefill = MjMethodPrefillScope.maybeOf(ctx);
                    return ShushuWorkbenchPage(
                      id: id,
                      trial: trial,
                      embedded: true,
                      initialBirth: prefill?.initialBirth,
                      initialMoment: prefill?.initialMoment,
                      initialHourBranch: prefill?.initialHourBranch,
                      initialQuestion: prefill?.initialQuestion,
                      autoCast: prefill?.autoCast ?? false,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MjFolioHeader extends StatelessWidget {
  const MjFolioHeader({
    required this.no,
    required this.name,
    required this.cat,
    required this.brief,
    required this.st,
  });
  final int no;
  final String name;
  final String cat;
  final String brief;
  final MethodStyle st;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: MjGlassPanel(
        radius: 26,
        padding: const EdgeInsets.fromLTRB(MjGrid.s2, MjGrid.s2, MjGrid.s4, MjGrid.s2),
        tinted: true,
        tint: st.accent,
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, size: 20),
            color: MjColors.textSecondary,
            tooltip: '返回',
          ),
          Container(
            width: 3,
            height: 62,
            margin: const EdgeInsets.only(top: 8, right: MjGrid.s3),
            decoration: BoxDecoration(
              color: st.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '卷之${no.toString().padLeft(2, '0')} · ${cat.toUpperCase()}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 9,
                    letterSpacing: 1.8,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 23,
                    height: 1.2,
                    letterSpacing: 1.2,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  st.motto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    color: st.accent.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: MjGrid.s2),
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.28)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              st.tips.isEmpty ? '本门排盘' : st.tips.first.split('；').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 9.5,
                color: MjColors.textMuted,
              ),
            ),
          ),
          ],
        ),
      ),
    );
  }
}

class MjSealRollHeader extends StatelessWidget {
  const MjSealRollHeader({
    required this.no,
    required this.name,
    required this.cat,
    required this.brief,
    required this.st,
  });
  final int no;
  final String name;
  final String cat;
  final String brief;
  final MethodStyle st;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: MjGlassPanel(
        radius: 27,
        padding: EdgeInsets.zero,
        tinted: true,
        tint: st.accent,
        child: Stack(
          children: [
          Positioned(
            right: -6,
            bottom: -22,
            child: Text(
              st.seal,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 92,
                height: 1,
                color: st.accent.withValues(alpha: 0.14),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(MjGrid.s2, MjGrid.s3, MjGrid.s4, MjGrid.s3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new, size: 17),
                  color: MjColors.textSecondary,
                  tooltip: '返回',
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '第 $no 门 · ${cat.toUpperCase()}',
                            style: TextStyle(
                              fontFamily: MjFont.mono,
                              fontSize: 9,
                              letterSpacing: 1.6,
                              color: st.accent.withValues(alpha: 0.9),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Container(height: 1, color: st.accent.withValues(alpha: 0.25))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        name,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 25,
                          height: 1.15,
                          letterSpacing: 1.5,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        st.motto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: st.accent.withValues(alpha: 0.75), width: 1.4),
                    color: st.accent.withValues(alpha: 0.10),
                  ),
                  child: Text(
                    st.seal,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 20,
                      color: st.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ],
        ),
      ),
    );
  }
}

class MjArcBannerHeader extends StatelessWidget {
  const MjArcBannerHeader({
    required this.no,
    required this.name,
    required this.cat,
    required this.brief,
    required this.st,
  });
  final int no;
  final String name;
  final String cat;
  final String brief;
  final MethodStyle st;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: MjGlassPanel(
        radius: 27,
        padding: const EdgeInsets.fromLTRB(MjGrid.s4, MjGrid.s2, MjGrid.s4, MjGrid.s4),
        tinted: true,
        tint: st.accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new, size: 17),
                  color: MjColors.textPrimary,
                  tooltip: '返回',
                ),
                const Spacer(),
                Text(
                  'NO.${no.toString().padLeft(2, '0')} / ${cat.toUpperCase()}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 9,
                    letterSpacing: 1.8,
                    color: st.accent.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MjGrid.s1),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: MjColors.inkBase.withValues(alpha: 0.55),
                    border: Border.all(color: st.accent, width: 1.4),
                  ),
                  child: Text(
                    st.seal,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 25,
                      color: st.accent,
                    ),
                  ),
                ),
                const SizedBox(width: MjGrid.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 24,
                          height: 1.2,
                          letterSpacing: 1.4,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        st.motto,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.5,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: MjGrid.s3),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in st.tips.take(3))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: MjColors.inkBase.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: st.accent.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      t,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 9.5,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class MjAtlasHeader extends StatelessWidget {
  const MjAtlasHeader({
    required this.no,
    required this.name,
    required this.cat,
    required this.brief,
    required this.st,
  });
  final int no;
  final String name;
  final String cat;
  final String brief;
  final MethodStyle st;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: MjGlassPanel(
        radius: 27,
        padding: const EdgeInsets.fromLTRB(MjGrid.s3, MjGrid.s2, MjGrid.s4, MjGrid.s2),
        tinted: true,
        tint: st.accent,
        child: Stack(
          children: [
          Positioned(
            right: 56,
            top: 8,
            child: CustomPaint(
              size: const Size(76, 76),
              painter: _MjStarRingPainter(color: st.accent),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new, size: 17),
                color: MjColors.textSecondary,
                tooltip: '返回',
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ASTRA · ${no.toString().padLeft(2, '0')} · ${cat.toUpperCase()}',
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 9,
                          letterSpacing: 2,
                          color: st.accent.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$name ${st.seal}',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 24,
                          height: 1.2,
                          letterSpacing: 1.6,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        st.motto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          ],
        ),
      ),
    );
  }
}

class _MjStarRingPainter extends CustomPainter {
  const _MjStarRingPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.35);
    canvas.drawCircle(c, size.width / 2 - 6, ring);
    canvas.drawCircle(c, size.width / 2 - 17, Paint()..style = PaintingStyle.stroke..strokeWidth = 0.6..color = color.withValues(alpha: 0.22));
    final dot = Paint()..color = color.withValues(alpha: 0.8);
    for (var i = 0; i < 12; i++) {
      final a = i * 3.1415926 / 6;
      final r = (i % 3 == 0) ? size.width / 2 - 6 : size.width / 2 - 17;
      canvas.drawCircle(c + Offset(r * _cos(a), r * _sin(a)), i % 3 == 0 ? 1.7 : 1.0, dot);
    }
  }

  double _cos(double a) {
    // 12 等分余弦，避免引入 dart:math
    const c = [1.0, 0.866, 0.5, 0.0, -0.5, -0.866, -1.0, -0.866, -0.5, 0.0, 0.5, 0.866];
    return c[((a / (3.1415926 / 6)).round()) % 12];
  }

  double _sin(double a) {
    const s = [0.0, 0.5, 0.866, 1.0, 0.866, 0.5, 0.0, -0.5, -0.866, -1.0, -0.866, -0.5];
    return s[((a / (3.1415926 / 6)).round()) % 12];
  }

  @override
  bool shouldRepaint(covariant _MjStarRingPainter old) => old.color != color;
}

class MjTabletHeader extends StatelessWidget {
  const MjTabletHeader({
    required this.no,
    required this.name,
    required this.cat,
    required this.brief,
    required this.st,
  });
  final int no;
  final String name;
  final String cat;
  final String brief;
  final MethodStyle st;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(MjGrid.s4, MjGrid.s2, MjGrid.s4, MjGrid.s3),
      child: Column(
        children: [
          MjGlassPanel(
            radius: 24,
            padding: EdgeInsets.zero,
            tinted: true,
            tint: st.accent,
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 74,
                  decoration: BoxDecoration(
                    color: st.accent.withValues(alpha: 0.18),
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(MjRadius.inner)),
                    border: Border(right: BorderSide(color: st.accent.withValues(alpha: 0.4))),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    st.seal,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 30,
                      color: st.accent,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(MjGrid.s3, MjGrid.s2, MjGrid.s3, MjGrid.s2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '牌 · ${no.toString().padLeft(2, '0')} · ${cat.toUpperCase()}',
                          style: TextStyle(
                            fontFamily: MjFont.mono,
                            fontSize: 9,
                            letterSpacing: 1.6,
                            color: MjColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          name,
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 21,
                            height: 1.2,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          st.motto,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10.5,
                            color: MjColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close, size: 18),
                  color: MjColors.textMuted,
                  tooltip: '返回',
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _MjTabletMetaCell(label: '门类', value: cat)),
              const SizedBox(width: 6),
              Expanded(child: _MjTabletMetaCell(label: '取法', value: brief.isEmpty ? '本门排盘' : brief)),
              const SizedBox(width: 6),
              Expanded(child: _MjTabletMetaCell(label: '提示', value: st.tips.isEmpty ? '—' : st.tips.first)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MjTabletMetaCell extends StatelessWidget {
  const _MjTabletMetaCell({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: 8.5,
              letterSpacing: 1,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10,
              color: MjColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
