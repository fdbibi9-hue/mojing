/// 墨荆 · 八字 · 时辰反推（bazi-reverse）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 本文件为「八字 · 时辰反推」单独生成的页面骨架：卷首为本人单独编写，
/// 排盘输入 / 结果 / AI 解读由该门引擎主体嵌入。
library;

import 'package:flutter/material.dart';

import '../../data/method_style.dart';
import '../../design/tokens.dart';
import '../../engine/shushu/registry.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/surface.dart';
import '../shushu_workbench_page.dart';

class BaziReverseMethodPage extends StatelessWidget {
  const BaziReverseMethodPage({super.key, this.trial});

  final String? trial;
  static const String _id = 'bazi-reverse';

  @override
  Widget build(BuildContext context) {
    final def = shushuById(_id);
    final st = methodStyleOf(_id);
    final name = def?.name ?? '八字 · 时辰反推';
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
              _ArcBannerHeader(no: 8, name: name, cat: cat, brief: brief, st: st),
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

class _ArcBannerHeader extends StatelessWidget {
  const _ArcBannerHeader({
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
