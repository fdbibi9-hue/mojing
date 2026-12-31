/// 登录过期温和提示条：暖金墨纸风格，零蓝色。
///
/// 只在 `sessionExpired && !isLoggedIn` 时出现；关掉后不再打扰。
/// 重新登录不会丢掉本地排盘、设置与历史。
/// 跳转登录页由上层页面注入，避免 widgets 反向依赖 pages。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../state/app_state.dart';
import 'ink_paper.dart';

class SessionExpiredBanner extends StatelessWidget {
  const SessionExpiredBanner({super.key, this.onRelogin});

  /// 点击「重新登录」时由页面负责打开登录页。
  final VoidCallback? onRelogin;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.maybeOf(context);
    if (state == null || !state.sessionExpired || state.isLoggedIn) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: MjInkPaper(
        key: const ValueKey('session-expired-banner'),
        radius: MjRadius.inner,
        padding: const EdgeInsets.fromLTRB(
          MjGrid.s4,
          MjGrid.s3,
          MjGrid.s2,
          MjGrid.s3,
        ),
        tint: MjColors.goldLine,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '登录已过期，请重新登录',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 14.5,
                      height: 1.35,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '你的本地排盘、设置与历史记录都完整保留，重新登录后即可恢复。',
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
            const SizedBox(width: MjGrid.s2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  key: const ValueKey('session-expired-dismiss'),
                  tooltip: '关掉提示',
                  padding: const EdgeInsets.all(MjGrid.s1),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: MjColors.textMuted,
                  ),
                  onPressed: state.dismissSessionExpired,
                ),
                const SizedBox(height: MjGrid.s1),
                MjInkCapsule(
                  key: const ValueKey('session-expired-relogin'),
                  label: '重新登录',
                  active: true,
                  onTap: onRelogin,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
