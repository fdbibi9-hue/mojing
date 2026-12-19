/// 墨荆 · 卡巴拉本命（kabbalah）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 本文件为「卡巴拉本命」单独生成的页面骨架：卷首为本人单独编写，
/// 排盘输入 / 结果 / AI 解读由该门引擎主体嵌入。
library;

import 'package:flutter/material.dart';

import '../../data/method_style.dart';
import '../../design/tokens.dart';
import '../../engine/shushu/registry.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/surface.dart';
import '../shushu_workbench_page.dart';

class KabbalahMethodPage extends StatelessWidget {
  const KabbalahMethodPage({super.key, this.trial});

  final String? trial;
  static const String _id = 'kabbalah';

  @override
  Widget build(BuildContext context) {
    final def = shushuById(_id);
    final st = methodStyleOf(_id);
    final name = def?.name ?? '卡巴拉本命';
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
              _SealRollHeader(no: 36, name: name, cat: cat, brief: brief, st: st),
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

class _SealRollHeader extends StatelessWidget {
  const _SealRollHeader({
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
