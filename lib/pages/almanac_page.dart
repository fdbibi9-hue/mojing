/// 每日黄历详览 + 择吉日。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../domain/models/almanac.dart';
import '../engine/almanac_offline.dart';
import '../engine/personal_almanac.dart';
import '../engine/types.dart';
import '../engine/local_conclusion.dart';
import '../widgets/local_conclusion_card.dart';
import '../remote/almanac_api.dart';
import '../remote/auth_api.dart' show AuthApi, fmtPoints;
import '../state/app_state.dart';
import 'auth_page.dart';
import 'almanac_person_picker.dart';
import '../widgets/ink_paper.dart';
import '../widgets/page_shell.dart';
import '../widgets/personal_fortune_chart.dart';
import '../widgets/states.dart';
import '../state/copy_text.dart';

class AlmanacPage extends StatefulWidget {
  const AlmanacPage({
    super.key,
    this.initialTab = 0,
    this.initialDate,
    this.focusTrend = false,
  });

  final int initialTab;
  final String? initialDate;
  final bool focusTrend;

  @override
  State<AlmanacPage> createState() => _AlmanacPageState();
}

class _AlmanacPageState extends State<AlmanacPage> {
  final _api = AlmanacApi(localBuilder: buildOfflineAlmanac);
  late int _tab;
  late DateTime _date;
  AlmanacLoad? _load;
  bool _busy = false;
  String _activity = kLuckyActivities.first;
  List<AlmanacDay> _lucky = const [];
  bool _luckyBusy = false;
  int? _openHour;
  Timer? _midnight;
  final _trendKey = GlobalKey();
  bool _trendReady = false;
  PersonalDayFortune? _personal;
  String? _personalStamp;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    _date = widget.initialDate != null
        ? parseYmd(widget.initialDate!)
        : DateTime(beijingNow().year, beijingNow().month, beijingNow().day);
    _reload();
    if (_tab == 1) _loadLucky();
    _armMidnight();
    // 首帧先完成转场，再挂载运势曲线，避免进页时阻塞动画。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _trendReady = true);
      if (widget.focusTrend) _scrollToTrend();
    });
  }

  void _scrollToTrend() {
    final ctx = _trendKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: MjMotion.panel,
      curve: MjMotion.softOut,
      alignment: 0.08,
    );
  }

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }

  void _armMidnight() {
    _midnight?.cancel();
    final now = beijingNow();
    final nextUtc = DateTime.utc(now.year, now.month, now.day + 1)
        .subtract(const Duration(hours: 8));
    var wait = nextUtc.difference(DateTime.now().toUtc());
    if (wait.isNegative) wait = const Duration(seconds: 2);
    _midnight = Timer(wait + const Duration(seconds: 1), () {
      if (!mounted) return;
      final today = beijingNow();
      setState(() {
        _date = DateTime(today.year, today.month, today.day);
      });
      _reload(force: true);
      if (_tab == 1) _loadLucky();
      _armMidnight();
    });
  }

  Future<void> _reload({bool force = false}) async {
    setState(() => _busy = true);
    try {
      final loaded = await _api.load(date: _date, force: force);
      if (!mounted) return;
      setState(() => _load = loaded);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _load = AlmanacLoad(
          day: buildOfflineAlmanac(_date),
          fromCache: false,
          offline: true,
        );
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadLucky() async {
    setState(() => _luckyBusy = true);
    try {
      final start = beijingNow();
      final days = <AlmanacDay>[];
      for (var i = 0; i < 30; i++) {
        final d = DateTime(start.year, start.month, start.day + i);
        days.add(buildOfflineAlmanac(d));
      }
      if (!mounted) return;
      setState(() => _lucky = filterLuckyDays(days, _activity));
      // 后台用缓存/网络结果替换，失败则保持离线列表。
      final remote = await _api.loadRange(start: start, days: 30);
      if (!mounted) return;
      setState(() => _lucky = filterLuckyDays(remote, _activity));
    } catch (_) {
      // 离线列表已展示
    } finally {
      if (mounted) setState(() => _luckyBusy = false);
    }
  }

  void _shift(int days) {
    setState(() {
      _date = DateTime(_date.year, _date.month, _date.day + days);
      _openHour = null;
    });
    _reload();
  }

  void _goToday() {
    final t = beijingNow();
    setState(() {
      _date = DateTime(t.year, t.month, t.day);
      _openHour = null;
    });
    _reload();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(picked.year, picked.month, picked.day);
      _openHour = null;
      _tab = 0;
    });
    _reload();
  }

  Future<void> _copy() async {
    final day = _load?.day;
    if (day == null) return;
    final person = AppScope.maybeRead(context)?.selectedAlmanacPerson;
    final text = person == null
        ? day.toPlainText()
        : buildPersonalDayFortune(
            birth: person,
            date: _date,
            almanac: day,
          ).toPlainText();
    await copyToClipboard(text);
    if (!mounted) return;
    AppScope.maybeRead(context)?.triggerHaptic();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(person == null ? '今日黄历已复制' : '个人专属黄历已复制')),
    );
  }

  void _jumpToDay(String ymd) {
    setState(() {
      _date = parseYmd(ymd);
      _tab = 0;
      _openHour = null;
    });
    _reload();
  }

  bool get _isToday {
    final t = beijingNow();
    return _date.year == t.year && _date.month == t.month && _date.day == t.day;
  }

  PersonalDayFortune? _fortuneFor(AlmanacDay day, BirthInfo? person) {
    if (person == null) {
      _personal = null;
      _personalStamp = null;
      return null;
    }
    final stamp =
        '${almanacPersonKeyOf(person)}|${day.date}|${day.dayPillar}|${day.fortuneScore}|${_date.year}-${_date.month}-${_date.day}';
    if (_personalStamp == stamp && _personal != null) return _personal;
    _personalStamp = stamp;
    _personal = buildPersonalDayFortune(
      birth: person,
      date: _date,
      almanac: day,
    );
    return _personal;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: MjPageShell(
      title: '每日黄历',
      subtitle: _tab == 0 ? '历注详览' : '未来三十日',
      actions: [
        if (_tab == 0)
          IconButton(
            tooltip: '一键复制今日黄历',
            onPressed: _copy,
            icon: Icon(Icons.copy_rounded, size: 18, color: MjColors.goldBright),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _DailyCheckinEntry(),
          const SizedBox(height: MjGrid.s3),
          _DateBar(
            date: _date,
            busy: _busy,
            onPrev: () => _shift(-1),
            onNext: () => _shift(1),
            onToday: _goToday,
            onPick: _pickDate,
          ),
          const SizedBox(height: MjGrid.s3),
          const Align(
            alignment: Alignment.centerLeft,
            child: AlmanacPersonChip(),
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              MjInkCapsule(
                label: '今日黄历',
                active: _tab == 0,
                onTap: () => setState(() => _tab = 0),
              ),
              const SizedBox(width: 8),
              MjInkCapsule(
                label: '择吉日',
                active: _tab == 1,
                onTap: () {
                  setState(() => _tab = 1);
                  if (_lucky.isEmpty) _loadLucky();
                },
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
          if (_tab == 0) _buildAlmanac() else _buildLucky(),
        ],
      ),
      ),
    );
  }

  Widget _buildAlmanac() {
    final day = _load?.day;
    if (day == null) {
      return Text(
        '正在展开黄历…',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 13,
          color: MjColors.textMuted,
        ),
      );
    }
    final currentHour = _isToday ? beijingHourBranch() : -1;
    final person = AppScope.maybeOf(context)?.selectedAlmanacPerson;
    final personal = _fortuneFor(day, person);
    final conclusion = concludeAlmanac(
      day,
      personalNote: personal == null
          ? null
          : '已按「${person?.name ?? '所选人物'}」叠加个人运势参考。',
    );
    return RepaintBoundary(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocalConclusionCard(conclusion: conclusion),
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MjFortuneSeal(fortune: personal?.fortune ?? day.dayFortune),
              const SizedBox(width: MjGrid.s4),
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
                    Text(
                      day.lunarDate,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 20,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${day.pillarsLine}  属${day.zodiac}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    MjScoreBar(score: personal?.score ?? day.fortuneScore),
                    if (_load?.offline == true) ...[
                      const SizedBox(height: 6),
                      Text(
                        '离线推演',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.amber,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        if (personal == null)
          MjInkPaper(
            child: Text(
              '选择已排盘人物即可查看专属运势与一年趋势折线图',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.7,
                color: MjColors.textSecondary,
              ),
            ),
          )
        else ...[
          RepaintBoundary(
            child: MjInkPaper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _section('${personal.natal.displayName} · 专属今日运势'),
                  Text(
                    '${personal.natal.fourPillarsLine}  日主${personal.natal.dayMasterStem}${personal.natal.dayMasterElement}  ${personal.natal.strengthLevel}  属${personal.natal.zodiac}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      height: 1.55,
                      color: MjColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    personal.summary,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      height: 1.75,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      MjInkCapsule(label: '流日十神 ${personal.liuRiTenGod}'),
                      MjInkCapsule(label: '五行契合 ${personal.wuxingFit}'),
                      for (final it in personal.interactions.take(3))
                        MjInkCapsule(label: it.kind),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    personal.interactionLine,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.6,
                      color: MjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  PersonalFiveDimBars(fortune: personal),
                  Text(
                    '幸运色 ${personal.luckyColor}    幸运方位 ${personal.luckyDirection}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    personal.pitfall,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.6,
                      color: MjColors.amber,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    personal.advice,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.6,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          KeyedSubtree(
            key: _trendKey,
            child: _trendReady
                ? PersonalFortuneTrend(
                    birth: personal.natal.birth,
                    from: DateTime(_date.year, _date.month, _date.day),
                    onViewDay: _jumpToDay,
                  )
                : const SizedBox(height: 196),
          ),
        ],
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Text(
            personal?.summary ?? day.fortuneSummary,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 15,
              height: 1.75,
              color: MjColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section(personal == null ? '宜' : '专属宜'),
              _wrapTags(personal?.suitable ?? day.suitable, MjColors.jade),
              const SizedBox(height: MjGrid.s3),
              _section(personal == null ? '忌' : '专属忌'),
              _wrapTags(personal?.avoid ?? day.avoid, MjColors.error),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section('四柱与节气'),
              _kv('年柱', day.yearPillar),
              _kv('月柱', day.monthPillar),
              _kv('日柱', day.dayPillar),
              _kv('节气', day.solarTerm.current.isEmpty ? '—' : day.solarTerm.current),
              _kv(
                '下一节气',
                day.solarTerm.next.name.isEmpty
                    ? '—'
                    : '${day.solarTerm.next.name}  ${day.solarTerm.next.date}',
              ),
              if (day.festivals.isNotEmpty) _kv('节日', day.festivals.join('、')),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section('神煞历注'),
              _grid([
                ('值神', day.zhiShen),
                ('建除', day.jianChu),
                ('星宿', day.xiu),
                ('纳音', day.naYin),
                ('冲煞', day.chongSha),
                ('彭祖', day.pengZu),
                ('胎神', day.taiShen),
              ]),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section('吉神宜趋'),
              _wrapTags(day.jiShen, MjColors.jade),
              const SizedBox(height: MjGrid.s3),
              _section('凶煞宜忌'),
              _wrapTags(day.xiongSha, MjColors.error),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjInkPaper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section('五神方位'),
              _grid([
                ('喜神', day.directions.xi),
                ('福神', day.directions.fu),
                ('财神', day.directions.cai),
                ('阳贵', day.directions.yangGui),
                ('阴贵', day.directions.yinGui),
              ]),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        Text(
          '十二时辰',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 16,
            color: MjColors.textPrimary,
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        for (var i = 0; i < day.hours.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _HourTile(
              hour: day.hours[i],
              current: i == currentHour,
              open: _openHour == i,
              onTap: () => setState(() => _openHour = _openHour == i ? null : i),
            ),
          ),
      ],
      ),
    );
  }

  Widget _buildLucky() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in kLuckyActivities)
              MjInkCapsule(
                label: a,
                active: _activity == a,
                onTap: () {
                  setState(() => _activity = a);
                  _loadLucky();
                },
              ),
          ],
        ),
        const SizedBox(height: MjGrid.s4),
        if (_luckyBusy && _lucky.isEmpty)
          Text(
            '正在按「$_activity」筛选未来三十日…',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              color: MjColors.textMuted,
            ),
          )
        else if (_lucky.isEmpty)
          Text(
            '未来三十日内暂无明确宜「$_activity」的日子，可换一项再看。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.7,
              color: MjColors.textMuted,
            ),
          )
        else
          for (final d in _lucky)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MjInkPaper(
                onTap: () {
                  setState(() {
                    _date = parseYmd(d.date);
                    _tab = 0;
                    _openHour = null;
                  });
                  _reload();
                },
                padding: const EdgeInsets.all(MjGrid.s4),
                child: Row(
                  children: [
                    MjFortuneSeal(fortune: d.dayFortune, compact: true),
                    const SizedBox(width: MjGrid.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${d.date}  ${d.weekday}',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 13,
                              color: MjColors.textPrimary,
                            ),
                          ),
                          Text(
                            '${d.lunarMonthDay}  ${d.dayPillar}日',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              color: MjColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            d.chongSha,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11,
                              color: MjColors.textMuted,
                            ),
                          ),
                          Text(
                            '宜 ${d.suitable.take(5).join('、')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11.5,
                              color: MjColors.jade,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18, color: MjColors.textMuted),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          t,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 15,
            color: MjColors.textPrimary,
          ),
        ),
      );

  Widget _kv(String k, String v) => MjKvRow(label: k, value: v);

  Widget _grid(List<(String, String)> items) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final it in items)
          SizedBox(
            width: 148,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                color: MjColors.inkRaised,
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.22),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    it.$1,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    it.$2.isEmpty ? '—' : it.$2,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.45,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _wrapTags(List<String> items, Color tone) {
    if (items.isEmpty) {
      return Text(
        '无',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 12,
          color: MjColors.textMuted,
        ),
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final t in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.pill),
              color: tone.withValues(alpha: 0.10),
              border: Border.all(color: tone.withValues(alpha: 0.35)),
            ),
            child: Text(
              t,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: tone,
              ),
            ),
          ),
      ],
    );
  }
}

class _DateBar extends StatelessWidget {
  const _DateBar({
    required this.date,
    required this.busy,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onPick,
  });

  final DateTime date;
  final bool busy;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          _DateIcon(icon: Icons.chevron_left, onTap: onPrev),
          Expanded(
            child: GestureDetector(
              onTap: onPick,
              child: Column(
                children: [
                  Text(
                    formatYmd(date),
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  Text(
                    busy ? '同步中' : '点此选日期',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: onToday,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Text(
                '今日',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.goldBright,
                ),
              ),
            ),
          ),
          _DateIcon(icon: Icons.chevron_right, onTap: onNext),
        ],
      ),
    );
  }
}

class _DateIcon extends StatelessWidget {
  const _DateIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, color: MjColors.goldBright),
      ),
    );
  }
}

class _HourTile extends StatelessWidget {
  const _HourTile({
    required this.hour,
    required this.current,
    required this.open,
    required this.onTap,
  });

  final AlmanacHour hour;
  final bool current;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luckTone = hour.luck == '吉' ? MjColors.jade : MjColors.error;
    return MjInkPaper(
      onTap: onTap,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                hour.name,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: current ? MjColors.goldBright : MjColors.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${hour.ganZhi}  ${hour.range}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
              if (current)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '此时',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.goldBright,
                    ),
                  ),
                ),
              Text(
                '${hour.tianShen} · ${hour.luck}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: luckTone,
                ),
              ),
            ],
          ),
          if (open) ...[
            const SizedBox(height: 8),
            Text(
              hour.chongSha,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '宜 ${hour.suitable.isEmpty ? '无' : hour.suitable.join('、')}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                height: 1.6,
                color: MjColors.jade,
              ),
            ),
            Text(
              '忌 ${hour.avoid.isEmpty ? '无' : hour.avoid.join('、')}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                height: 1.6,
                color: MjColors.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}


/// 黄历页顶部「每日签到」入口：直接复用 App 的每日签到接口。
class _DailyCheckinEntry extends StatefulWidget {
  const _DailyCheckinEntry();

  @override
  State<_DailyCheckinEntry> createState() => _DailyCheckinEntryState();
}

class _DailyCheckinEntryState extends State<_DailyCheckinEntry> {
  final _auth = const AuthApi();
  bool _busy = false;
  String? _notice;

  Future<void> _checkIn() async {
    final state = AppScope.maybeRead(context);
    if (state == null || !state.isLoggedIn || _busy) return;
    final token = state.token;
    if (token == null || token.isEmpty) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final res = await _auth.checkIn(token);
      await state.refreshUser();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _notice = '签到成功，+${fmtPoints(res.amount)} 积分，当前 ${fmtPoints(res.balance)} 分';
      });
    } catch (e) {
      final msg = e.toString();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _notice = (msg.contains('409') || msg.contains('已签到'))
            ? '今天已经签到过了，明天再来'
            : '签到失败，请稍后再试';
      });
    }
  }

  Future<void> _openLogin() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AuthPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.maybeOf(context);
    final loggedIn = state?.isLoggedIn ?? false;
    final checked = state?.rewards?.todayCheckedIn ?? false;
    final points = state?.points ?? 0;
    final sub = !loggedIn
        ? '登录后每日签到领积分'
        : checked
            ? '今日已签到 · 当前积分 ${fmtPoints(points)}'
            : '今日可签到 · 当前积分 ${fmtPoints(points)}';
    return MjInkPaper(
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s4,
        vertical: MjGrid.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 18,
                color: MjColors.goldBright,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '每日签到',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 15,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (!loggedIn)
                MjInkCapsule(
                  label: '去登录',
                  active: true,
                  onTap: _openLogin,
                )
              else if (checked)
                const MjInkCapsule(label: '今日已签到')
              else
                MjInkCapsule(
                  label: _busy ? '签到中…' : '立即签到',
                  active: true,
                  onTap: _busy ? null : _checkIn,
                ),
            ],
          ),
          if (_notice != null) ...[
            const SizedBox(height: 6),
            Text(
              _notice!,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.jade,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
