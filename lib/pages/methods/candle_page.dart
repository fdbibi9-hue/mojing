/// 墨荆 · 烛占 · 烟占 · 蜡占（candle）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 本文件为「烛占 · 烟占 · 蜡占」单独生成的页面骨架：卷首为本人单独编写，
/// 排盘输入 / 结果 / AI 解读由该门引擎主体嵌入。
library;

import 'package:flutter/material.dart';

import '../../data/method_style.dart';
import '../../design/tokens.dart';
import '../../engine/shushu/registry.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/surface.dart';
import '../shushu_workbench_page.dart';

class CandleMethodPage extends StatelessWidget {
  const CandleMethodPage({super.key, this.trial});

  final String? trial;
  static const String _id = 'candle';

  @override
  Widget build(BuildContext context) {
    final def = shushuById(_id);
    final st = methodStyleOf(_id);
    final name = def?.name ?? '烛占 · 烟占 · 蜡占';
    final cat = def?.category ?? '术数';
    final brief = def?.brief ?? '';
    return Scaffold(
      backgroundColor: MjColors.inkBase,
      body: MjAmbientBackdrop(
        glass: true,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _AtlasHeader(no: 44, name: name, cat: cat, brief: brief, st: st),
              Expanded(
                child: ShushuWorkbenchPage(id: _id, trial: trial, embedded: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AtlasHeader extends StatelessWidget {
  const _AtlasHeader({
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
              painter: _StarRingPainter(color: st.accent),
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

class _StarRingPainter extends CustomPainter {
  const _StarRingPainter({required this.color});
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
  bool shouldRepaint(covariant _StarRingPainter old) => old.color != color;
}
