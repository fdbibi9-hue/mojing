import '../ui_kit.dart';

import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../remote/auth_api.dart' show MjRewards;
import '../state/remote_config.dart';

/// 开始解读按钮文案：切换档位后只展示当前模式，必须由用户点击才发起请求。
String interpretStartButtonLabel(
  InterpretMode mode, {
  String? costLabel,
  bool retry = false,
}) {
  if (retry) return '重试解读（不重复扣积分）';
  switch (mode) {
    case InterpretMode.quick:
      return costLabel == null || costLabel.isEmpty
          ? '开始快速解读'
          : '开始快速解读（消耗 $costLabel）';
    case InterpretMode.full:
      return costLabel == null || costLabel.isEmpty
          ? '开始完整解读'
          : '开始完整解读（消耗 $costLabel）';
    case InterpretMode.exclusive:
      return costLabel == null || costLabel.isEmpty
          ? '开始墨荆专属解读'
          : '开始墨荆专属解读（消耗 $costLabel）';
  }
}

/// 解读档位切换条：快速 / 完整；紫微斗数额外提供「墨荆专属」。
///
/// - 快速：只依据这张盘的基本信息解读；
/// - 完整：基础盘面 + 古籍资料目录与原文；
/// - 墨荆专属：完整基础上加入墨荆紫微数据集，仅紫微斗数可用，价格 = 完整 × 2。
class InterpretModeBar extends StatelessWidget {
  const InterpretModeBar({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.system,
    this.rewards,
    this.fullEnabled = true,
    this.fullHint = '本门暂未收录完整口径资料',
    this.methodId,
  });

  final InterpretMode mode;
  final ValueChanged<InterpretMode> onChanged;

  /// 计价体系：'ziwei' / 'heming' / 'standard'
  final String system;
  final MjRewards? rewards;

  /// 是否有「资料」可喂给完整档；false → 完整按钮置灰
  final bool fullEnabled;
  final String fullHint;

  /// 门类 id。传入后，完整解读是否可用、按钮文字和提示语以线上配置为准。
  final String? methodId;

  bool get _supportsExclusive => system == 'ziwei' && methodId == 'ziwei';

  List<InterpretMode> get _all => [
        InterpretMode.quick,
        InterpretMode.full,
        if (_supportsExclusive) InterpretMode.exclusive,
      ];

  bool _fullOn(MjFullInterpretConfig cfg) {
    final id = methodId;
    if (id == null || id.isEmpty) return fullEnabled;
    return cfg.isAvailable(id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RemoteConfigService.instance,
      builder: (context, _) => _buildBar(context),
    );
  }

  Widget _buildBar(BuildContext context) {
    final cfg = RemoteConfigService.instance.config.fullInterpret;
    final fullOn = _fullOn(cfg);
    final fullHintText = cfg.disabledHint;
    final modes = _all;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            color: MjColors.surfaceSubtle,
            border: Border.all(color: MjColors.hairline, width: 1),
          ),
          child: Row(
            children: [
              for (final m in modes)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: m == modes.last ? 0 : 4,
                    ),
                    child: _chip(context, m, cfg, fullOn, fullHintText),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        Text(
          switch (mode) {
            InterpretMode.quick =>
              '当前模式：快速解读。只依据这张盘的基本信息做重点解读，确认后点击下方「开始解读」，不会自动发起请求。',
            InterpretMode.full =>
              '当前模式：完整解读。在基础盘面之上带入古籍资料目录与原文，确认后点击下方「开始解读」，不会自动发起请求。',
            InterpretMode.exclusive =>
              '当前模式：墨荆专属解读。完整解读基础上再加入墨荆紫微数据集，价格是完整解读的 2 倍，确认后点击下方「开始解读」。',
          },
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            height: 1.7,
            color: MjColors.textMuted,
          ),
        ),
        if (_supportsExclusive) ...[
          const SizedBox(height: 4),
          Text(
            '「墨荆专属解读」只有紫微斗数有，其他术数暂不提供。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              height: 1.6,
              color: MjColors.goldLine,
            ),
          ),
        ],
        if (!fullOn) ...[
          const SizedBox(height: MjGrid.s2),
          Text(
            fullHintText,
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

  Widget _chip(
    BuildContext context,
    InterpretMode m,
    MjFullInterpretConfig cfg,
    bool fullOn,
    String fullHintText,
  ) {
    final disabled = m != InterpretMode.quick && !fullOn;
    final selected = mode == m;
    final label = disabled
        ? cfg.disabledLabel
        : '${m.label} · ${interpretCostLabel(system, m, rewards)}';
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
                  fullHintText,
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
      child: AnimatedContainer(
        duration: MjMotion.micro,
        curve: MjMotion.softOut,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s2,
          vertical: 9,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: selected ? MjColors.goldBright : Colors.transparent,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}
