/// 「带我看懂这张盘」分步导读：轻量底部弹层，可随时退出。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'surface.dart';

class ChartGuideStep {
  const ChartGuideStep({required this.title, required this.body});
  final String title;
  final String body;
}

Future<void> showChartGuide(
  BuildContext context, {
  required String title,
  required List<ChartGuideStep> steps,
}) async {
  if (steps.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ChartGuideSheet(title: title, steps: steps),
  );
}

class _ChartGuideSheet extends StatefulWidget {
  const _ChartGuideSheet({required this.title, required this.steps});
  final String title;
  final List<ChartGuideStep> steps;

  @override
  State<_ChartGuideSheet> createState() => _ChartGuideSheetState();
}

class _ChartGuideSheetState extends State<_ChartGuideSheet> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final total = widget.steps.length;
    return Container(
      key: const ValueKey('chart-guide-sheet'),
      margin: const EdgeInsets.all(MjGrid.s3),
      padding: EdgeInsets.fromLTRB(
        MjGrid.s5,
        MjGrid.s4,
        MjGrid.s5,
        MediaQuery.of(context).viewPadding.bottom + MjGrid.s4,
      ),
      decoration: BoxDecoration(
        color: MjColors.inkRaised,
        borderRadius: BorderRadius.circular(MjRadius.outer),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  '退出',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          Text(
            '第 ${_index + 1} 步，共 $total 步',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            step.title,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 18,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            step.body,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13.5,
              height: 1.65,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s5),
          Row(
            children: [
              if (_index > 0)
                TextButton(
                  onPressed: () => setState(() => _index -= 1),
                  child: Text(
                    '上一步',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
              const Spacer(),
              MjPillButton(
                label: _index + 1 >= total ? '看完了' : '下一步',
                onPressed: () {
                  if (_index + 1 >= total) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() => _index += 1);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
