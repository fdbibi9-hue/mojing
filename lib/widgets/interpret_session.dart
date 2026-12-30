/// 解读会话容器：模式栏 + 手动开始 + 进度/结果 + 追问。
///
/// 紫微、八字、吠陀与各门术数页共用这一套，避免每页复制同一段样板。
/// 切换档位只更新选择，必须由用户点击「开始解读」才发起请求。
library;

import 'package:flutter/material.dart';

import '../core/smart_model_select.dart';
import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../remote/auth_api.dart' show MjRewards, fmtPoints;
import '../state/app_state.dart';
import '../state/ux_copy.dart';
import '../state/remote_config.dart';
import 'onboarding_tip.dart';
import 'interpret_mode_bar.dart';
import 'interpret_result.dart';
import 'model_picker.dart';
import 'page_shell.dart';
import 'surface.dart';

class InterpretSessionPanel extends StatelessWidget {
  const InterpretSessionPanel({
    super.key,
    required this.mode,
    required this.onModeChanged,
    required this.system,
    required this.rewards,
    required this.busy,
    required this.onStart,
    this.fullEnabled = true,
    this.fullHint = '本门暂未收录完整口径资料',
    this.localEnabled = true,
    this.localHint = '本门暂未收录本地模板',
    this.error,
    this.errorAction,
    this.errorActionLabel,
    this.progress,
    this.progressLabel = 'AI 解读生成中',
    this.text,
    this.resultTitle,
    this.loggedIn = true,
    this.onLogin,
    this.followUp,
    this.modeHint,
    this.showSectionTitle = true,
    this.showModelPicker = true,
    this.startFilled = true,
    this.startEnabled = true,
    this.startLabel,
    this.keepStartWhenResult = false,
    this.busyStartLabel,
    this.afterPickerGap = MjGrid.s3,
    this.methodId,
  });

  final InterpretMode mode;
  final ValueChanged<InterpretMode> onModeChanged;
  final String system;
  final MjRewards? rewards;
  final bool fullEnabled;
  final String fullHint;
  final bool localEnabled;
  final String localHint;
  final String? error;
  final VoidCallback? errorAction;
  final String? errorActionLabel;
  final bool busy;
  final AiProgress? progress;
  final String progressLabel;
  final String? text;
  final String? resultTitle;
  final bool loggedIn;
  final VoidCallback? onLogin;
  final VoidCallback onStart;
  final Widget? followUp;
  final String? modeHint;
  final bool showSectionTitle;
  final bool showModelPicker;
  final bool startFilled;
  final bool startEnabled;
  final String? startLabel;
  final bool keepStartWhenResult;
  final String? busyStartLabel;
  final double afterPickerGap;
  final String? methodId;

  bool get _fullBlocked {
    if (mode != InterpretMode.full) return false;
    final id = methodId;
    if (id == null || id.isEmpty) return !fullEnabled;
    return !RemoteConfigService.instance.config.fullInterpret.isAvailable(id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RemoteConfigService.instance,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final blocked = _fullBlocked;
    final cfg = RemoteConfigService.instance.config.fullInterpret;
    final cost = interpretCostLabel(system, mode, rewards);
    final label = blocked
        ? cfg.disabledLabel
        : (startLabel ??
            interpretStartButtonLabel(
              mode,
              retry: error != null,
              costLabel: cost,
            ));
    final showResult = text != null && text!.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showSectionTitle) ...[
          const MjSectionTitle(index: '解读', title: 'AI 解读'),
          const SizedBox(height: MjGrid.s3),
        ],
        MjOnboardingTip(
          hintKey: 'interpret_first',
          title: MjUxCopy.interpretGuideTitle,
          body: MjUxCopy.interpretGuideBody,
        ),
        InterpretModeBar(
          mode: mode,
          onChanged: onModeChanged,
          system: system,
          rewards: rewards,
          fullEnabled: fullEnabled,
          fullHint: fullHint,
          localEnabled: localEnabled,
          localHint: localHint,
          methodId: methodId,
        ),
        if (modeHint != null) ...[
          const SizedBox(height: MjGrid.s3),
          Text(
            modeHint!,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              height: 1.7,
              color: MjColors.textMuted,
            ),
          ),
        ],
        if (showModelPicker) ...[
          const SizedBox(height: MjGrid.s2),
          Align(
            alignment: Alignment.centerRight,
            child: ModelPickerButton(
              scene: mode == InterpretMode.full
                  ? MjSmartScene.full
                  : (system == 'shushu' || system == 'creative'
                      ? MjSmartScene.creative
                      : MjSmartScene.quick),
            ),
          ),
        ],
        SizedBox(height: afterPickerGap),
        ..._preFlightHints(context),
        if (error != null)
          MjNotice(
            text: error!,
            tone: MjNoticeTone.warn,
            action: errorAction ?? (loggedIn ? null : onLogin),
            actionLabel: errorActionLabel ?? (loggedIn ? null : '去登录'),
          ),
        if (keepStartWhenResult) ...[
          MjPillButton(
            label: busy ? (busyStartLabel ?? label) : label,
            expand: true,
            filled: startFilled,
            onPressed: (!startEnabled || busy || blocked) ? null : onStart,
          ),
          if (busy) ...[
            const SizedBox(height: MjGrid.s3),
            InterpretProgressCard(
              progress: progress,
              mode: mode,
              label: progressLabel,
            ),
          ],
          if (showResult) ...[
            const SizedBox(height: MjGrid.s4),
            InterpretResultCard(
              title: resultTitle ?? mode.label,
              text: text!,
            ),
            if (followUp != null) ...[
              const SizedBox(height: MjGrid.s3),
              followUp!,
            ],
          ],
        ] else if (busy)
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s3),
            child: InterpretProgressCard(
              progress: progress,
              mode: mode,
              label: progressLabel,
            ),
          )
        else if (text != null)
          InterpretResultCard(
            title: resultTitle ?? mode.label,
            text: text!,
          )
        else
          MjPillButton(
            label: label,
            expand: true,
            filled: startFilled,
            onPressed: (startEnabled && !blocked) ? onStart : null,
          ),
        if (!keepStartWhenResult &&
            !busy &&
            showResult &&
            followUp != null) ...[
          const SizedBox(height: MjGrid.s3),
          followUp!,
        ],
      ],
    );
  }

  /// 在用户点击前提前友好提醒「未登录」或「积分不足」，避免点击报错才困惑。
  List<Widget> _preFlightHints(BuildContext context) {
    if (mode == InterpretMode.local || busy || error != null) return const [];
    final state = AppScope.maybeOf(context);
    final isLogged = loggedIn && (state == null || state.token != null);
    if (!isLogged) {
      return [
        MjNotice(
          text: MjUxCopy.loginNeededForAi,
          tone: MjNoticeTone.info,
          action: onLogin,
          actionLabel: onLogin != null ? '去登录' : null,
        ),
        const SizedBox(height: MjGrid.s2),
      ];
    }
    final need = interpretCostPoints(system, mode, rewards);
    if (state != null && need != null && need > 0 && state.points + 0.0001 < need) {
      return [
        MjNotice(
          text:
              '当前余额 ${fmtPoints(state.points)} 积分，本次需要 ${fmtPoints(need)} 积分。${MjUxCopy.pointsInsufficientTip}',
          tone: MjNoticeTone.warn,
        ),
        const SizedBox(height: MjGrid.s2),
      ];
    }
    return const [];
  }
}
