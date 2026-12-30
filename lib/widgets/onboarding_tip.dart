/// 首次使用轻量新手引导提示卡。
///
/// 特点：
/// - 纯轻量容器，不占用 BackdropFilter 玻璃预算，零卡顿；
/// - 点击「知道了」后通过 [AppState.markHintSeen] 持久化，仅展示一次；
/// - 零蓝色，遵循墨金暖色与同心圆角（16px）规范。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../state/app_state.dart';

class MjOnboardingTip extends StatelessWidget {
  const MjOnboardingTip({
    super.key,
    required this.hintKey,
    required this.title,
    required this.body,
    this.dismissLabel = '知道了',
  });

  final String hintKey;
  final String title;
  final String body;
  final String dismissLabel;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.maybeOf(context);
    if (state != null && state.hasSeenHint(hintKey)) {
      return const SizedBox.shrink();
    }
    return Container(
      key: ValueKey('onboarding-tip-$hintKey'),
      margin: const EdgeInsets.only(bottom: MjGrid.s4),
      padding: const EdgeInsets.fromLTRB(
        MjGrid.s4,
        MjGrid.s3,
        MjGrid.s3,
        MjGrid.s3,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.goldLine.withValues(alpha: 0.12),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.tips_and_updates_outlined,
              size: 16,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(width: MjGrid.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    height: 1.55,
                    color: MjColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (state != null)
            TextButton(
              key: ValueKey('onboarding-dismiss-$hintKey'),
              onPressed: () => state.markHintSeen(hintKey),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: MjGrid.s2,
                  vertical: 4,
                ),
                minimumSize: const Size(44, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                dismissLabel,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: MjColors.goldBright,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
