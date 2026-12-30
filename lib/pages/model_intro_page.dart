/// 模型介绍 —— 主页 03 区块与「查看全部模型」的落地页。
///
/// 定位：不堆参数，讲清楚「有哪些模型、各自适合什么、怎么选」。
/// 数据来源：`kModelTiers`（7 档分组）+ `/api/models`（在线可用清单）。
library;

import 'package:flutter/material.dart';

import '../data/model_tiers.dart';
import '../state/remote_config.dart';
import '../state/ux_copy.dart';
import '../widgets/onboarding_tip.dart';
import '../widgets/remote_announcements.dart';
import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import '../widgets/model_picker.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import 'model_group_purchase_page.dart';

class ModelIntroPage extends StatefulWidget {
  const ModelIntroPage({super.key});

  @override
  State<ModelIntroPage> createState() => _ModelIntroPageState();
}

class _ModelIntroPageState extends State<ModelIntroPage> {
  Future<List<AiModel>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= const AiApi().models(token: AppScope.of(context).token);
  }

  @override
  Widget build(BuildContext context) {
    return MjPageShell(
      title: '模型介绍',
      subtitle: '七档分组 · 各有所长',
      child: ListenableBuilder(
        listenable: RemoteConfigService.instance,
        builder: (context, _) => FutureBuilder<List<AiModel>>(
        future: _future ?? const AiApi().models(),
        builder: (context, snap) {
          final online = snap.data ?? const <AiModel>[];
          final onlineLabels = {
            for (final m in online)
              if (!m.smart) m.label.toLowerCase(),
          };
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MjOnboardingTip(
                hintKey: 'model_intro_first',
                title: '新手选模型小建议',
                body: MjUxCopy.modelIntroTip,
              ),
              // 卷首
              MjPaperCard(
                padding: const EdgeInsets.all(MjGrid.s5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MOJING · MODEL LEDGER',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 9.5,
                        letterSpacing: 2.4,
                        color: MjColors.goldLine.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: MjGrid.s2),
                    Text(
                      RemoteConfigService.instance.config.introTitle,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 24,
                        height: 1.35,
                        letterSpacing: 1.2,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: MjGrid.s3),
                    Text(
                      RemoteConfigService.instance.config.introBody,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        height: 1.9,
                        color: MjColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: MjGrid.s4),
                    Row(
                      children: [
                        _Stat(
                          value: '${RemoteConfigService.instance.config.modelTiers.length}',
                          label: '档位',
                        ),
                        _Stat(
                          value: online.isEmpty
                              ? '${RemoteConfigService.instance.config.modelTiers.fold<int>(0, (n, t) => n + t.labels.length)}'
                              : '${onlineLabels.length}',
                          label: '可选模型',
                        ),
                        const _Stat(value: '自动', label: '智能换源'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MjGrid.s5),

              // 怎么选
              const MjSectionTitle(index: '选', title: '怎么选'),
              const SizedBox(height: MjGrid.s3),
              const MjRemoteAnnouncements(placement: 'modelIntro'),
              for (final tip in RemoteConfigService.instance.config.howTo)
                _HowTo(seal: tip.seal, title: tip.title, body: tip.body),
              const SizedBox(height: MjGrid.s5),

              // 七档
              const MjSectionTitle(index: '档', title: '七档速览'),
              const SizedBox(height: MjGrid.s3),
              for (final tier in RemoteConfigService.instance.config.modelTiers.where((t) =>
                  onlineLabels.isEmpty ||
                  t.labels.any((l) => onlineLabels.contains(l.toLowerCase())))) ...[
                _TierCard(tier: tier, onlineLabels: onlineLabels),
                const SizedBox(height: MjGrid.s3),
              ],

              const SizedBox(height: MjGrid.s2),
              const Center(child: ModelPickerButton()),
              const SizedBox(height: MjGrid.s3),
              Center(
                child: MjPillButton(
                  label: '解锁更多模型群组',
                  icon: Icons.workspace_premium_rounded,
                  filled: false,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ModelGroupPurchasePage(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: MjGrid.s4),
              MjDisclaimer(RemoteConfigService.instance.config.introDisclaimer),
              const SizedBox(height: MjGrid.s8),
            ],
          );
        },
      ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 22,
              color: MjColors.goldBright,
              fontFeatures: MjFont.tabularNums,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              letterSpacing: 1.2,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _HowTo extends StatelessWidget {
  const _HowTo({required this.seal, required this.title, required this.body});

  final String seal;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              seal,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 13,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(width: MjGrid.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    height: 1.75,
                    color: MjColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  const _TierCard({required this.tier, required this.onlineLabels});

  final MjModelTier tier;
  final Set<String> onlineLabels;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              color: MjColors.goldLine.withValues(alpha: 0.10),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              tier.seal,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 17,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(width: MjGrid.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      tier.name,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 16,
                        letterSpacing: 1.5,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${tier.labels.where((l) => onlineLabels.isEmpty || onlineLabels.contains(l.toLowerCase())).length} 款',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10.5,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  tier.fit,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.6,
                    color: MjColors.textSecondary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final label in tier.labels.where((l) =>
                        onlineLabels.isEmpty ||
                        onlineLabels.contains(l.toLowerCase())))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 11,
                            color: MjColors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}