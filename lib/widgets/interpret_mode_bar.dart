import 'package:flutter/material.dart';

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
    case InterpretMode.local:
      return '查看本地摘要（免费）';
    case InterpretMode.quick:
      return costLabel == null || costLabel.isEmpty
          ? '开始快速解读'
          : '开始快速解读（消耗 $costLabel）';
    case InterpretMode.full:
      return costLabel == null || costLabel.isEmpty
          ? '开始完整解读'
          : '开始完整解读（消耗 $costLabel）';
  }
}

/// 解读三档统一切换条：本地 / 快速 / 完整。
///
/// - 本地：本地模板，断网可用，最快，不耗积分；
/// - 快速：基础盘面充实解读，不少于 1000 字（quick 价）；
/// - 完整：基础盘面 + 本门口径资料深度长文，不少于 5000 字（full 价）；该门没资料时置灰。
///
/// 切换档位只更新当前选择，不会自动发起解读；用户需再点「开始解读」。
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

  /// 有没有写本地模板；false → 本地按钮置灰（没写本地解读的门）
  final bool localEnabled;
  final String localHint;

  /// 门类 id。传入后，完整解读是否可用、按钮文字和提示语以线上配置为准。
  final String? methodId;

  static const List<InterpretMode> _all = [
    InterpretMode.local,
    InterpretMode.quick,
    InterpretMode.full,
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
              for (final m in _all)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: m == _all.last ? 0 : 4,
                    ),
                    child: _chip(context, m),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        Text(
          mode == InterpretMode.local
              ? '当前模式：本地摘要。确认后点击下方按钮查看，不会自动开始。'
              : '当前模式：${mode.label}解读。确认后点击下方「开始解读」，不会自动发起请求。',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            height: 1.7,
            color: MjColors.textMuted,
          ),
        ),
        if (!fullOn || !localEnabled) ...[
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
          if (!fullOn)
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

  Widget _chip(BuildContext context, InterpretMode m) {
    final localOff = m == InterpretMode.local && !localEnabled;
    final cfg = RemoteConfigService.instance.config.fullInterpret;
    final fullOn = _fullOn(cfg);
    final disabled = localOff || (m == InterpretMode.full && !fullOn);
    final selected = mode == m;
    final label = m == InterpretMode.local
        ? (localOff ? '本地 · 未收录' : '本地 · 免费')
        : disabled
        ? cfg.disabledLabel
        : '${m.label} · ${interpretCostLabel(system, m, rewards)}';
    final hint = localOff
        ? localHint
        : cfg.disabledHint;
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
