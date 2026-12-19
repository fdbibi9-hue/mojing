/// 墨荆 · 达摩一掌经（yizhangjing）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 本文件为「达摩一掌经」单独生成的页面骨架：卷首为本人单独编写，
/// 排盘输入 / 结果 / AI 解读由该门引擎主体嵌入。
library;

import 'package:flutter/material.dart';

import '../../data/method_style.dart';
import '../../design/tokens.dart';
import '../../engine/shushu/registry.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/surface.dart';
import '../shushu_workbench_page.dart';

class YizhangjingMethodPage extends StatelessWidget {
  const YizhangjingMethodPage({super.key, this.trial});

  final String? trial;
  static const String _id = 'yizhangjing';

  @override
  Widget build(BuildContext context) {
    final def = shushuById(_id);
    final st = methodStyleOf(_id);
    final name = def?.name ?? '达摩一掌经';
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
              _TabletHeader(no: 25, name: name, cat: cat, brief: brief, st: st),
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

class _TabletHeader extends StatelessWidget {
  const _TabletHeader({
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
              Expanded(child: _MetaCell(label: '门类', value: cat)),
              const SizedBox(width: 6),
              Expanded(child: _MetaCell(label: '取法', value: brief.isEmpty ? '本门排盘' : brief)),
              const SizedBox(width: 6),
              Expanded(child: _MetaCell(label: '提示', value: st.tips.isEmpty ? '—' : st.tips.first)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaCell extends StatelessWidget {
  const _MetaCell({required this.label, required this.value});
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
