/// 流派切换条 —— 与紫微盘面的视角切换同一套胶囊样式。
///
/// 只在有 2 个及以上流派时出现；单流派不显示切换（用户口径：没有就正常）。
/// 选中的流派只影响解读口径，不改变盘面事实。
library;

import 'package:flutter/material.dart';

import '../data/schools.dart';
import '../design/tokens.dart';

class SchoolChips extends StatelessWidget {
  const SchoolChips({
    super.key,
    required this.schools,
    required this.index,
    required this.onChanged,
  });

  final List<School> schools;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    if (schools.length < 2) return const SizedBox.shrink();
    final safeIndex = index.clamp(0, schools.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '流派',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                letterSpacing: 1.5,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Text(
              '${schools.length} 派 · 默认 ${schools.first.name}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s2),
        Wrap(
          spacing: MjGrid.s2,
          runSpacing: MjGrid.s2,
          children: [
            for (var i = 0; i < schools.length; i++)
              GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MjGrid.s3,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.pill),
                    color: i == safeIndex
                        ? MjColors.goldLine.withValues(alpha: 0.12)
                        : Colors.transparent,
                    border: Border.all(
                      color: i == safeIndex
                          ? MjColors.goldBright
                          : MjColors.goldLine.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    schools[i].name,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      color: i == safeIndex
                          ? MjColors.goldBright
                          : MjColors.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: MjGrid.s2),
        Text(
          schools[safeIndex].prompt,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            height: 1.7,
            color: MjColors.textMuted,
          ),
        ),
      ],
    );
  }
}
