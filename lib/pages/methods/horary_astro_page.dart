/// 墨荆 · 卜卦占星（horary-astro）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 本文件为「卜卦占星」单独生成的页面骨架：卷首为本人单独编写，
/// 排盘输入 / 结果 / AI 解读由该门引擎主体嵌入。
library;

import 'package:flutter/material.dart';

import '../../data/method_style.dart';
import '../../design/tokens.dart';
import '../../engine/shushu/registry.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/surface.dart';
import '../shushu_workbench_page.dart';

class HoraryAstroMethodPage extends StatelessWidget {
  const HoraryAstroMethodPage({super.key, this.trial});

  final String? trial;
  static const String _id = 'horary-astro';

  @override
  Widget build(BuildContext context) {
    final def = shushuById(_id);
    final st = methodStyleOf(_id);
    final name = def?.name ?? '卜卦占星';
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
              _FolioHeader(no: 42, name: name, cat: cat, brief: brief, st: st),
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

class _FolioHeader extends StatelessWidget {
  const _FolioHeader({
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
