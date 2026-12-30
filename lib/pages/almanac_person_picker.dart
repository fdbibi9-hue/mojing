/// 每日黄历「人物选择胶囊」：大众黄历 + 已排盘历史人物。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/personal_almanac.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import '../widgets/ink_paper.dart';
import 'bazi_page.dart';

/// 胶囊芯片，点击弹出底部人物列表。
class AlmanacPersonChip extends StatelessWidget {
  const AlmanacPersonChip({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.maybeOf(context);
    final person = state?.selectedAlmanacPerson;
    final label = person == null ? '大众黄历' : _shortName(person);
    return GestureDetector(
      onTap: () => showAlmanacPersonSheet(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: MjColors.goldBright.withValues(alpha: 0.14),
          border: Border.all(color: MjColors.goldBright.withValues(alpha: 0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_outline, size: 14, color: MjColors.goldBright),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 148),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: MjColors.goldBright,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.expand_more, size: 16, color: MjColors.goldBright),
          ],
        ),
      ),
    );
  }
}

String _shortName(BirthInfo b) {
  final name = (b.name ?? '').trim();
  if (name.isNotEmpty) return name;
  return '${b.year}.${b.month}.${b.day}';
}

Future<void> showAlmanacPersonSheet(BuildContext context) async {
  final state = AppScope.maybeRead(context);
  if (state == null) return;
  state.triggerHaptic();
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => const _PersonSheet(),
  );
}

class _PersonSheet extends StatelessWidget {
  const _PersonSheet();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final people = state.almanacPeople;
    final selected = state.almanacPersonKey;
    final bottom = MediaQuery.of(context).viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + bottom),
      child: MjInkPaper(
        padding: const EdgeInsets.fromLTRB(
          MjGrid.s5,
          MjGrid.s4,
          MjGrid.s5,
          MjGrid.s4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '选择黄历人物',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 18,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '选中后主页卡片与完整黄历会同步显示该人物的专属运势。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                height: 1.6,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            _PersonTile(
              title: '大众黄历',
              subtitle: '不绑定命盘，查看当日通用宜忌',
              active: selected == AppState.almanacPublicKey ||
                  state.selectedAlmanacPerson == null,
              onTap: () async {
                await state.setAlmanacPersonKey(AppState.almanacPublicKey);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
            if (people.isEmpty) ...[
              const SizedBox(height: MjGrid.s3),
              Text(
                '去排盘后即可解锁个人专属黄历',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  height: 1.7,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              Align(
                alignment: Alignment.centerLeft,
                child: MjInkCapsule(
                  label: '去排盘',
                  active: true,
                  onTap: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BaziPage(),
                      ),
                    );
                  },
                ),
              ),
            ] else ...[
              const SizedBox(height: MjGrid.s2),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.48,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: people.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final b = people[i];
                    final natal = buildPersonalNatal(b);
                    final key = AppState.birthHistoryKey(b);
                    return _PersonTile(
                      title: natal.displayName,
                      subtitle:
                          '${natal.genderLabel} · ${natal.birthLine} · 日主${natal.dayMasterStem} · 属${natal.zodiac}',
                      active: selected == key,
                      onTap: () async {
                        await state.setAlmanacPersonKey(key);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          color: active
              ? MjColors.goldBright.withValues(alpha: 0.14)
              : MjColors.inkRaised,
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.28),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 15,
                color: active ? MjColors.goldBright : MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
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
    );
  }
}
