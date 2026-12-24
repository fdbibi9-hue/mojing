import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../remote/auth_api.dart' show MjRewards;

/// 解读三档统一切换条：本地 / 快速 / 完整。
///
/// - 本地：本地模板，断网可用，最快，不耗积分；
/// - 快速：只讲基础盘面要点，预计约 20–40 秒（quick 价）；
/// - 完整：基础盘面 + 本门口径资料，预计约 1.5–2 分钟（full 价）；该门没资料时置灰。
class InterpretModeBar extends StatelessWidget {
  const InterpretModeBar({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.system,
    this.rewards,
    this.fullEnabled = true,
    this.fullHint = '本门暂未收录完整口径资料',
    this.localEnabled = true,
    this.localHint = '本门暂未收录本地模板',
  });

  final InterpretMode mode;
  final ValueChanged<InterpretMode> onChanged;

  /// 计价体系：'ziwei' / 'heming' / 'standard'
  final String system;
  final MjRewards? rewards;

  /// 是否有「资料」可喂给完整档；false → 完整按钮置灰
  final bool fullEnabled;
  final String fullHint;

  /// 有没有写本地模板；false → 本地按钮置灰（没写本地解读的门）
  final bool localEnabled;
  final String localHint;

  static const List<InterpretMode> _all = [
    InterpretMode.local,
    InterpretMode.quick,
    InterpretMode.full,
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final m in _all)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: m == _all.last ? 0 : MjGrid.s2,
                  ),
                  child: _chip(context, m),
                ),
              ),
          ],
        ),
        if (!fullEnabled || !localEnabled) ...[
          const SizedBox(height: MjGrid.s2),
          if (!localEnabled)
            Text(
              '$localHint，本地档暂不可用；可切换「快速」或「完整」由 AI 解读。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
          if (!fullEnabled)
            Text(
              '$fullHint，完整档暂不可用；可切换「快速」由 AI 解读。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
        ],
      ],
    );
  }

  Widget _chip(BuildContext context, InterpretMode m) {
    final localOff = m == InterpretMode.local && !localEnabled;
    final disabled = localOff || (m == InterpretMode.full && !fullEnabled);
    final selected = mode == m;
    final label = m == InterpretMode.local
        ? (localOff ? '本地 · 未收录' : '本地 · 免费')
        : disabled
            ? '${m.label} · 未收录'
            : '${m.label} · ${interpretCostLabel(system, m, rewards)}';
    final hint = localOff ? localHint : fullHint;
    final fg = selected
        ? MjColors.textOnGold
        : disabled
            ? MjColors.textMuted.withValues(alpha: 0.55)
            : MjColors.textSecondary;
    return GestureDetector(
      onTap: () {
        if (disabled) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  hint,
                  style: const TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                  ),
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
          return;
        }
        onChanged(m);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s2,
          vertical: MjGrid.s2,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: selected ? MjColors.goldBright : Colors.transparent,
          border: Border.all(
            color: disabled
                ? MjColors.textMuted.withValues(alpha: 0.22)
                : MjColors.goldLine.withValues(alpha: 0.3),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}
