/// 主页「每日黄历」实时卡片。
library;

import 'dart:async';

import '../ui_kit.dart';

import '../design/tokens.dart';
import '../domain/models/almanac.dart';
import '../engine/almanac_offline.dart';
import '../engine/personal_almanac.dart';
import '../engine/types.dart';
import '../remote/almanac_api.dart';
import '../state/app_state.dart';
import 'almanac_person_picker.dart';
import '../widgets/ink_paper.dart';
import 'almanac_page.dart';
import 'daily_lot_page.dart';

class AlmanacHomeCard extends StatefulWidget {
  const AlmanacHomeCard({super.key});

  @override
  State<AlmanacHomeCard> createState() => _AlmanacHomeCardState();
}

class _AlmanacHomeCardState extends State<AlmanacHomeCard> {
  final _api = AlmanacApi(localBuilder: buildOfflineAlmanac);
  AlmanacLoad? _load;
  bool _busy = false;
  Timer? _midnight;
  String _ymd = beijingYmd();
  PersonalDayFortune? _personal;
  String? _personalStamp;

  @override
  void initState() {
    super.initState();
    _refresh();
    _armMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }

  void _armMidnight() {
    _midnight?.cancel();
    final now = beijingNow();
    final next = DateTime.utc(now.year, now.month, now.day + 1)
        .subtract(const Duration(hours: 8));
    var wait = next.difference(DateTime.now().toUtc());
    if (wait.isNegative) wait = const Duration(seconds: 2);
    _midnight = Timer(wait + const Duration(seconds: 1), () {
      if (!mounted) return;
      _ymd = beijingYmd();
      _refresh(force: true);
      _armMidnight();
    });
  }

  Future<void> _refresh({bool force = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final loaded = await _api.load(force: force);
      if (!mounted) return;
      setState(() {
        _load = loaded;
        _ymd = loaded.day.date;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _load = AlmanacLoad(
          day: buildOfflineAlmanac(beijingNow()),
          fromCache: false,
          offline: true,
        );
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openAlmanac({int tab = 0, String? date, bool focusTrend = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AlmanacPage(
          initialTab: tab,
          initialDate: date,
          focusTrend: focusTrend,
        ),
      ),
    );
  }

  void _openLot() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DailyLotPage()),
    );
  }

  PersonalDayFortune? _fortuneFor(AlmanacDay? day, BirthInfo? person) {
    if (day == null || person == null) {
      _personal = null;
      _personalStamp = null;
      return null;
    }
    final stamp =
        '${almanacPersonKeyOf(person)}|${day.date}|${day.dayPillar}|${day.fortuneScore}';
    if (_personalStamp == stamp && _personal != null) return _personal;
    _personalStamp = stamp;
    _personal = buildPersonalDayFortune(
      birth: person,
      date: parseYmd(day.date),
      almanac: day,
    );
    return _personal;
  }

  @override
  Widget build(BuildContext context) {
    final day = _load?.day;
    final person = AppScope.maybeOf(context)?.selectedAlmanacPerson;
    final personal = _fortuneFor(day, person);
    final seal = personal?.fortune ?? day?.dayFortune ?? '平';
    final score = personal?.score ?? day?.fortuneScore ?? 0;
    return RepaintBoundary(
      child: MjInkPaper(
      padding: const EdgeInsets.fromLTRB(MjGrid.s5, MjGrid.s5, MjGrid.s5, MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '每日黄历',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  letterSpacing: 1,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              _SyncBadge(
                busy: _busy,
                offline: _load?.offline ?? false,
                onTap: () {
                  AppScope.maybeOf(context)?.triggerHaptic();
                  _refresh(force: true);
                },
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          const Align(
            alignment: Alignment.centerLeft,
            child: AlmanacPersonChip(),
          ),
          const SizedBox(height: MjGrid.s3),
          if (day == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s4),
              child: Text(
                '正在展开今日黄历…',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${day.date}  ${day.weekday}',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13,
                          color: MjColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        day.lunarDate,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 16,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        day.pillarsLine,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                MjFortuneSeal(fortune: seal, compact: true),
              ],
            ),
            const SizedBox(height: MjGrid.s3),
            MjScoreBar(score: score),
            const SizedBox(height: MjGrid.s3),
            Text(
              personal?.summary ?? day.fortuneSummary,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                height: 1.7,
                color: MjColors.textSecondary,
              ),
            ),
            if (personal != null) ...[
              const SizedBox(height: MjGrid.s3),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  MjInkCapsule(label: '流日十神 ${personal.liuRiTenGod}'),
                  if (personal.interactions.isNotEmpty)
                    MjInkCapsule(label: personal.interactions.first.kind),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                personal.interactionLine,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  height: 1.55,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '幸运色 ${personal.luckyColor}    幸运方位 ${personal.luckyDirection}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              _TodayFortunePanel(personal: personal, day: day),
              const SizedBox(height: MjGrid.s3),
              Align(
                alignment: Alignment.centerLeft,
                child: MjInkCapsule(
                  label: '看运势曲线',
                  active: true,
                  onTap: () => _openAlmanac(date: _ymd, focusTrend: true),
                ),
              ),
            ],
            const SizedBox(height: MjGrid.s3),
            _YiJiRow(
              label: '宜',
              items: (personal?.suitable ?? day.suitable).take(4).toList(),
              good: true,
            ),
            const SizedBox(height: 6),
            _YiJiRow(
              label: '忌',
              items: (personal?.avoid ?? day.avoid).take(4).toList(),
              good: false,
            ),
            const SizedBox(height: MjGrid.s3),
            Text(
              '${day.chongSha}    财神 ${day.directions.cai}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
          ],
          const SizedBox(height: MjGrid.s4),
          Row(
            children: [
              Expanded(
                child: MjInkCapsule(
                  label: '完整黄历',
                  active: true,
                  onTap: () => _openAlmanac(date: _ymd),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MjInkCapsule(
                  label: '择吉日',
                  onTap: () => _openAlmanac(tab: 1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MjInkCapsule(
                  label: '每日一签',
                  onTap: _openLot,
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}


class _TodayFortunePanel extends StatelessWidget {
  const _TodayFortunePanel({required this.personal, required this.day});

  final PersonalDayFortune personal;
  final AlmanacDay day;

  @override
  Widget build(BuildContext context) {
    final metrics = <(String, int, Color)>[
      ('事业', personal.career, MjColors.jade),
      ('财运', personal.wealth, MjColors.amber),
      ('感情', personal.love, MjColors.cinnabar),
      ('健康', personal.health, MjColors.jade),
      ('贵人', personal.noble, MjColors.goldBright),
    ];
    AlmanacHour? luckyHour;
    for (final h in day.hours) {
      if (h.luck == '吉') {
        luckyHour = h;
        break;
      }
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: MjColors.goldBright.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 14, color: MjColors.goldBright),
              const SizedBox(width: 5),
              Text(
                '今日运势五维',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 13,
                  letterSpacing: 0.5,
                  color: MjColors.goldBright,
                ),
              ),
              const Spacer(),
              if (luckyHour != null)
                Text(
                  '吉时 ${luckyHour.name} ${luckyHour.range}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.jade,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final m in metrics)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        Text(
                          m.$1,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10.5,
                            color: MjColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${m.$2}',
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: m.$3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: (m.$2.clamp(0, 100)) / 100.0,
                            minHeight: 3.5,
                            backgroundColor: MjColors.textMuted.withValues(alpha: 0.16),
                            valueColor: AlwaysStoppedAnimation(m.$3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (personal.advice.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tips_and_updates_outlined, size: 13, color: MjColors.amber),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '今日锦囊：${personal.advice}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      height: 1.55,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({
    required this.busy,
    required this.offline,
    required this.onTap,
  });

  final bool busy;
  final bool offline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = busy
        ? '同步中'
        : (offline ? '离线推演' : '实时同步');
    final color = offline ? MjColors.amber : MjColors.jade;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(color: color.withValues(alpha: 0.55)),
          color: color.withValues(alpha: 0.10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              busy ? Icons.sync : Icons.refresh,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _YiJiRow extends StatelessWidget {
  const _YiJiRow({
    required this.label,
    required this.items,
    required this.good,
  });

  final String label;
  final List<String> items;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final tone = good ? MjColors.jade : MjColors.error;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            color: tone.withValues(alpha: 0.14),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 12,
              color: tone,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in items)
                Text(
                  t,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textSecondary,
                  ),
                ),
              if (items.isEmpty)
                Text(
                  '无',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
