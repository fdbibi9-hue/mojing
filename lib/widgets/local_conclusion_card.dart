/// 本地结论卡：结果页顶部先给白话总结、倾向与 2–3 条重点。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/local_conclusion.dart';
import 'surface.dart';
import '../state/ux_copy.dart';
import '../state/remote_config.dart';

class LocalConclusionCard extends StatelessWidget {
  const LocalConclusionCard({
    super.key,
    required this.conclusion,
    this.onStartGuide,
  });

  final LocalConclusion conclusion;
  final VoidCallback? onStartGuide;

  Color get _toneColor {
    switch (conclusion.tendency) {
      case LocalTendency.auspicious:
        return MjColors.goldBright;
      case LocalTendency.steady:
        return MjColors.textSecondary;
      case LocalTendency.mindful:
        return MjColors.amber;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!RemoteConfigService.instance.config.feature('localConclusion')) {
      return const SizedBox.shrink();
    }
    final title = conclusion.title.trim().isEmpty
        ? MjUxCopy.conclusionTitleDefault
        : conclusion.title;
    return MjPaperCard(
      key: const ValueKey('local-conclusion-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lightbulb_outline, size: 16, color: MjColors.goldBright),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  color: _toneColor.withValues(alpha: 0.14),
                  border: Border.all(color: _toneColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  '整体 · ${conclusion.tendency.label}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _toneColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            conclusion.summary,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 14,
              height: 1.55,
              fontWeight: FontWeight.w500,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          for (final tip in conclusion.highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '· ',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.goldBright,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        height: 1.55,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (onStartGuide != null) ...[
            const SizedBox(height: MjGrid.s2),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('chart-guide-start'),
                onPressed: onStartGuide,
                icon: Icon(Icons.tour_outlined, size: 16, color: MjColors.goldBright),
                label: Text(
                  MjUxCopy.conclusionGuideButton,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            '以上为本地规则速览，不构成预测或决策建议；完整盘面见下方。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
