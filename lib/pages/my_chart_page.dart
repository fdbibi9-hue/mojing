/// 我的命盘：选择或添加一张自己的命盘。
///
/// 选中的命盘会跟随账号同步，绑定 QQ 机器人「墨墨」后，
/// 可直接在 QQ 里发送 /我的黄历、/今日运势 查看这张盘的个人黄历与运势。
library;

import '../ui_kit.dart';

import '../design/tokens.dart';
import '../engine/personal_almanac.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import '../widgets/ink_paper.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import 'bazi_page.dart';

class MyChartPage extends StatefulWidget {
  const MyChartPage({super.key});

  @override
  State<MyChartPage> createState() => _MyChartPageState();
}

class _MyChartPageState extends State<MyChartPage> {
  bool _openingAdd = false;

  Future<void> _addChart() async {
    if (_openingAdd) return;
    final state = AppScope.read(context);
    final beforeKeys = state.history
        .map(AppState.birthHistoryKey)
        .toSet();
    final beforeLast = state.lastBirth;
    setState(() => _openingAdd = true);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const BaziPage()),
      );
      if (!mounted) return;
      final next = AppScope.read(context);
      final added = next.history.where((b) {
        final k = AppState.birthHistoryKey(b);
        return !beforeKeys.contains(k);
      }).toList();
      BirthInfo? pick;
      if (added.isNotEmpty) {
        pick = added.first;
      } else if (next.lastBirth != null &&
          (beforeLast == null ||
              AppState.birthHistoryKey(next.lastBirth!) !=
                  AppState.birthHistoryKey(beforeLast))) {
        pick = next.lastBirth;
      }
      if (pick != null) {
        await next.setMyChart(pick);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已设为我的命盘，QQ 机器人同步使用')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingAdd = false);
    }
  }

  Future<void> _pick(BirthInfo b) async {
    final state = AppScope.read(context);
    await state.setMyChart(b);
    if (!mounted) return;
    state.triggerHaptic();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已设为我的命盘，QQ 机器人同步使用')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final current = state.myChart;
    final currentKey = state.myChartKey;
    final people = state.history;
    return MjPageShell(
      title: '我的命盘',
      subtitle: '绑定给墨墨 · 个人黄历与今日运势',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MjPaperCard(
            key: const ValueKey('my-chart-current-card'),
            padding: const EdgeInsets.fromLTRB(
              MjGrid.s5,
              MjGrid.s4,
              MjGrid.s5,
              MjGrid.s4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _Badge(active: current != null),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        current == null ? '还没有选择命盘' : '墨墨正在使用这张命盘',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 17,
                          color: MjColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (current == null) ...[
                  Text(
                    '先添加或选择一张属于你的命盘。选好后，绑定 QQ 机器人「墨墨」，发送 /我的黄历 或 /今日运势 就能按这张盘查看。',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      height: 1.75,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ] else ...[
                  _CurrentChartSummary(birth: current),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    MjInkCapsule(
                      key: const ValueKey('my-chart-add-button'),
                      label: _openingAdd ? '正在打开…' : '添加命盘',
                      active: true,
                      onTap: _openingAdd ? null : _addChart,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  state.isLoggedIn
                      ? '已登录：选择后会自动同步到账号，QQ 机器人绑定同一账号即可读取。'
                      : '当前未登录：选择会先保存在本机，登录后自动同步到账号。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.6,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '从已排命盘中选择',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 17,
                  letterSpacing: 1,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '${people.length} 张',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 10,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          if (people.isEmpty)
            MjNotice(
              text: '还没有排盘记录。点击上方「添加命盘」填写出生信息，排盘后就会出现在这里。',
              tone: MjNoticeTone.info,
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: people.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final b = people[i];
                final key = AppState.birthHistoryKey(b);
                return _MyChartTile(
                  birth: b,
                  active: key == currentKey,
                  onTap: () => _pick(b),
                );
              },
            ),
          const SizedBox(height: MjGrid.s6),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.pill),
        color: (active ? MjColors.goldBright : MjColors.textMuted)
            .withValues(alpha: 0.14),
        border: Border.all(
          color: (active ? MjColors.goldBright : MjColors.goldLine)
              .withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        active ? '已选定' : '待选择',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: active ? MjColors.goldBright : MjColors.textMuted,
        ),
      ),
    );
  }
}

class _CurrentChartSummary extends StatelessWidget {
  const _CurrentChartSummary({required this.birth});
  final BirthInfo birth;

  @override
  Widget build(BuildContext context) {
    final natal = buildPersonalNatal(birth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          natal.displayName,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 22,
            color: MjColors.goldBright,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${natal.genderLabel} · ${natal.birthLine}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            height: 1.6,
            color: MjColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${natal.fourPillarsLine} · 日主${natal.dayMasterStem}${natal.dayMasterElement} · 属${natal.zodiac}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            height: 1.6,
            color: MjColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _MyChartTile extends StatelessWidget {
  const _MyChartTile({
    required this.birth,
    required this.active,
    required this.onTap,
  });

  final BirthInfo birth;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final natal = buildPersonalNatal(birth);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          color: active
              ? MjColors.goldBright.withValues(alpha: 0.12)
              : MjColors.inkRaised,
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    natal.displayName,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      color: active ? MjColors.goldBright : MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${natal.genderLabel} · ${natal.birthLine} · 日主${natal.dayMasterStem}${natal.dayMasterElement}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      height: 1.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              active ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: active ? MjColors.goldBright : MjColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
