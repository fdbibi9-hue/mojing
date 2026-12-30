/// /comprehensive — 综合：严格绑定单人已排盘命主的全景档案中心（v2.6.4 重构）。
///
/// 设计结构：
/// - 顶部：当前人物选择器（切换已排盘的人）+ 7 大场景快捷分类胶囊
/// - 无排盘时：清晰的价值预告空状态 + 「立即排盘」引导按钮，不无故渲染空白模块
/// - 有排盘后：按「运势走势 / 性格与天赋 / 事业财运 / 感情关系 / 健康作息 / 择日与开运 / 多术数对照」
///   7 大类别清晰分组，每张卡片写清中文说明并标明「本地免费」或「AI 详批 · 消耗积分」。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../state/remote_config.dart';
import '../state/ux_copy.dart';
import '../domain/models/cast_history.dart';
import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/lifekline.dart';
import '../engine/lifekline_more.dart';
import '../engine/synthesis.dart';
import '../engine/synthesis_index.dart';
import '../engine/types.dart';
import '../engine/vedic/vedic_engine.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/comprehensive_extras_cards.dart';
import '../widgets/comprehensive_insight_cards.dart';
import '../widgets/ink_paper.dart';
import '../widgets/life_kline.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'chart_page.dart';
import 'dataset_page.dart';
import 'heming_page.dart';
import 'index_page.dart';
import 'synthesis_page.dart';


String _klineLabel(KLineSystem s) => switch (s) {
      KLineSystem.ziwei => '紫微斗数',
      KLineSystem.bazi => '四柱八字',
      KLineSystem.vedic => '印度吠陀',
      KLineSystem.wuyun => '五运六气',
      KLineSystem.huangji => '皇极经世',
      KLineSystem.yizhang => '达摩一掌经',
      KLineSystem.numerology => '数灵学',
      KLineSystem.heluo => '河洛理数',
      KLineSystem.western => '西洋占星',
      KLineSystem.qizheng => '七政四余',
    };

enum _CompSection {
  all('全部'),
  fortune('运势走势'),
  talent('性格与天赋'),
  career('事业财运'),
  love('感情关系'),
  health('健康作息'),
  lucky('择日与开运'),
  compare('多术数对照');

  const _CompSection(this.label);
  final String label;
}

class ComprehensivePage extends StatefulWidget {
  const ComprehensivePage({super.key, this.onOpenShushu, this.initialBirth});

  /// 空态引导用：跳到术数工作台去排一张盘。
  final void Function(String id)? onOpenShushu;

  /// 从排盘结果页带入的当前命主（打开即严格绑定到该命主）。
  final BirthInfo? initialBirth;

  @override
  State<ComprehensivePage> createState() => _ComprehensivePageState();
}

class _ComprehensivePageState extends State<ComprehensivePage> {
  KLineSystem _system = KLineSystem.ziwei;
  bool _othersOpen = false;
  int _activeHistory = 0;
  int? _klineYear;
  LifeKLineData? _klineCache;
  String? _klineStamp;
  bool _initialBound = false;
  _CompSection _section = _CompSection.all;
  List<CastHistoryEntry> _recentCasts = const [];

  @override
  void initState() {
    super.initState();
    _loadRecentCasts();
  }

  Future<void> _loadRecentCasts() async {
    try {
      final list = await HistoryStore.load(scope: 'guest');
      if (!mounted) return;
      setState(() => _recentCasts = list.take(5).toList(growable: false));
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialBound) return;
    final target = widget.initialBirth;
    if (target == null) {
      _initialBound = true;
      return;
    }
    final state = AppScope.read(context);
    final key = AppState.birthHistoryKey(target);
    final idx = state.history
        .indexWhere((b) => AppState.birthHistoryKey(b) == key);
    if (idx >= 0) {
      _activeHistory = idx;
      _initialBound = true;
    } else {
      _initialBound = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppScope.read(context).rememberBirth(target);
        setState(() {
          _activeHistory = 0;
          _klineYear = null;
        });
      });
    }
  }

  void _openChartForNew() {
    if (widget.onOpenShushu != null) {
      widget.onOpenShushu!('ziwei');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChartPage()),
    );
  }

  void _askAiForBirth(BirthInfo birth, String question) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChartPage(initial: birth, initialAsk: question),
      ),
    );
  }

  void _openSynthesis(BirthInfo birth, SynthKind kind) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SynthesisPage(kind: kind, birth: birth),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final history = state.history;
    final synastryDone = state.synastryDone;
    final activeBirth = history.isEmpty
        ? null
        : history[_activeHistory.clamp(0, history.length - 1)];

    return MjPageShell(
      title: '综合',
      subtitle: '单人命盘全景档案',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 顶部人物选择器 / 无盘空状态 ──
          if (activeBirth == null)
            _buildEmptyState()
          else ...[
            _buildPersonPicker(history),
            const SizedBox(height: MjGrid.s3),
            _buildSectionFilter(),
            const SizedBox(height: MjGrid.s4),
            // 今日概览（可热更新开关 comprehensive.todayOverview / uiModules）
            if (RemoteConfigService.instance.config.feature('comprehensive.todayOverview') &&
                RemoteConfigService.instance.config.uiModules.sectionEnabled('todayOverview')) ...[
              TodayOverviewCard(birth: activeBirth),
              const SizedBox(height: MjGrid.s5),
            ],

            // ── 01 运势走势 ──
            if (_show(_CompSection.fortune)) ...[
              const _GroupHeading(
                no: '01',
                title: '运势走势',
                desc: '年度提要、12 个月流月、人生 K 线与本周 7 天提醒，全部本地免费推演',
              ),
              AnnualAndMonthlyCard(
                birth: activeBirth,
                onAskAi: (q) => _askAiForBirth(activeBirth, q),
              ),
              const SizedBox(height: MjGrid.s3),
              _buildKLineCard(activeBirth),
              const SizedBox(height: MjGrid.s3),
              WeeklyReminderCard(birth: activeBirth),
              const SizedBox(height: MjGrid.s6),
            ],

            // ── 02 性格与天赋 ──
            if (_show(_CompSection.talent)) ...[
              const _GroupHeading(
                no: '02',
                title: '性格与天赋',
                desc: '五行能量平衡雷达 + 天赋脑图与前世剧场，帮你看清自身长板',
              ),
              FiveElementsRadarCard(birth: activeBirth),
              const SizedBox(height: MjGrid.s3),
              _pairGrid(
                _FeatureEntryCard(
                  title: '天赋脑图',
                  desc: '按命盘拆出六类核心能力，并附上对应星曜依据（白话说明）',
                  isAi: false,
                  onTap: () => _openSynthesis(activeBirth, SynthKind.talent),
                ),
                _FeatureEntryCard(
                  title: '前世剧场',
                  desc: '以命宫、福德、迁移星曜为文学母题的三幕故事（虚构娱乐）',
                  isAi: false,
                  onTap: () => _openSynthesis(activeBirth, SynthKind.theatre),
                ),
              ),
              const SizedBox(height: MjGrid.s6),
            ],

            // ── 03 事业财运 ──
            if (_show(_CompSection.career)) ...[
              const _GroupHeading(
                no: '03',
                title: '事业财运',
                desc: '官禄财帛核心速览与日常问事决策辅助',
              ),
              CareerWealthCard(
                birth: activeBirth,
                onAskAi: (q) => _askAiForBirth(activeBirth, q),
              ),
              const SizedBox(height: MjGrid.s6),
            ],

            // ── 04 感情关系 ──
            if (_show(_CompSection.love)) ...[
              const _GroupHeading(
                no: '04',
                title: '感情关系',
                desc: '支持两个已排盘的人快速匹配，并可深入紫微合盘与四维关系指数',
              ),
              QuickPairMatchCard(
                primary: activeBirth,
                allBirths: history,
                onOpenHeming: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HemingPage()),
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              _FeatureEntryCard(
                title: '紫微合盘 · 深度双人关系',
                desc: '把两张命盘叠在一起，看夫妻宫、福德宫与四化如何互相触发',
                badgeLabel: synastryDone ? '已出结果 · 查看' : '本地免费 · 可选 AI',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HemingPage()),
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              _pairGrid(
                _indexCard(IndexKind.affinity, activeBirth, synastryDone),
                _indexCard(IndexKind.reunion, activeBirth, synastryDone),
              ),
              const SizedBox(height: MjGrid.s3),
              _pairGrid(
                _indexCard(IndexKind.business, activeBirth, synastryDone),
                _indexCard(IndexKind.friend, activeBirth, synastryDone),
              ),
              const SizedBox(height: MjGrid.s3),
              _FeatureEntryCard(
                title: '命定三人',
                desc: '按大限给夫妻宫打分，挑出人生三个关键关系窗口期',
                isAi: false,
                onTap: () => _openSynthesis(activeBirth, SynthKind.encounters),
              ),
              const SizedBox(height: MjGrid.s6),
            ],

            // ── 05 健康作息 ──
            if (_show(_CompSection.health)) ...[
              const _GroupHeading(
                no: '05',
                title: '健康作息',
                desc: '按五行偏弱提供作息饮食提醒与四维命理体检（不代替医疗建议）',
              ),
              HealthRhythmCard(birth: activeBirth),
              const SizedBox(height: MjGrid.s3),
              _FeatureEntryCard(
                title: '命理体检',
                desc: '健康、关系、事业、财务四维打分与弱宫提醒',
                isAi: false,
                onTap: () => _openSynthesis(activeBirth, SynthKind.checkup),
              ),
              const SizedBox(height: MjGrid.s6),
            ],

            // ── 06 择日与开运 ──
            if (_show(_CompSection.lucky)) ...[
              const _GroupHeading(
                no: '06',
                title: '择日与开运',
                desc: '复用每日黄历筛选专属吉日吉时，并提供幸运色、数字与方位参考',
              ),
              LuckyAndAuspiciousCard(birth: activeBirth),
              const SizedBox(height: MjGrid.s3),
              _FeatureEntryCard(
                title: '旺运地图',
                desc: '结合八宅命卦与八字喜用，给出床位与书桌方位建议',
                isAi: false,
                onTap: () => _openSynthesis(activeBirth, SynthKind.atlas),
              ),
              const SizedBox(height: MjGrid.s6),
            ],

            // ── 07 多术数对照（含三盘共振雷达、今日决策罗盘与未来十年节点） ──
            if (_show(_CompSection.compare)) ...[
              const _GroupHeading(
                no: '07',
                title: '多术数对照',
                desc: '把紫微、八字、吠陀、西洋占星与近期塔罗/占卜记录放在一起印证',
              ),
              MultiMethodCompareCard(
                birth: activeBirth,
                recentCasts: _recentCasts,
              ),
              const SizedBox(height: MjGrid.s3),
              ComprehensiveInsightCards(
                birth: activeBirth,
                onNeedChart: _openChartForNew,
                onOpenAi: _askAiForBirth,
              ),
              const SizedBox(height: MjGrid.s3),
              _FeatureEntryCard(
                title: '典籍资料库 · 跨术数速查',
                desc: '查看西洋占星、塔罗、紫微、八字原典与专业条文',
                isAi: false,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DatasetPage(initialId: 'western_astro'),
                  ),
                ),
              ),
              const SizedBox(height: MjGrid.s6),
            ],
          ],

          Divider(color: MjColors.goldLine.withValues(alpha: 0.15), height: 1),
          const SizedBox(height: MjGrid.s3),
          Text(
            '以上综合推演均为传统文化与算法演示，本地模块免费即时呈现，AI 深度解读需手动点击开始；不构成医疗、投资、法律或重大决策建议。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              height: 1.65,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  bool _show(_CompSection s) => _section == _CompSection.all || _section == s;

  /// 无排盘记录时的清晰价值预告空状态（不渲染任何虚假或无归属的模块）。
  Widget _buildEmptyState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MjPaperCard(
          key: const ValueKey('comp-empty-state'),
          padding: const EdgeInsets.all(MjGrid.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 18,
                    color: MjColors.goldBright,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '先有一张命盘，解锁专属综合档案',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 18,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s3),
              Text(
                '综合页的每一项分析都严格绑定单个已排盘的人。首次使用只需填出生日期即可排盘，无需注册登录；以下 7 大模块全部免费本地生成：',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  height: 1.6,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              for (final item in const [
                '01 运势走势：年度提要、12 个月流月、人生 K 线与每周提醒',
                '02 性格与天赋：五行平衡雷达图、天赋脑图与前世剧场',
                '03 事业财运：官禄财帛速览与今日决策罗盘',
                '04 感情关系：双人关系快测、紫微合盘与四维关系指数',
                '05 健康作息：五行养护节奏与四维命理体检',
                '06 择日与开运：近期专属吉日吉时、幸运色、数字与方位',
                '07 多术数对照：紫微、八字、吠陀、占星与塔罗一站比对',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '· $item',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      height: 1.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              const SizedBox(height: MjGrid.s4),
              MjPillButton(
                key: const ValueKey('comp-empty-go-chart'),
                label: MjUxCopy.comprehensiveEmptyCta,
                icon: Icons.auto_awesome_outlined,
                expand: true,
                onPressed: _openChartForNew,
              ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s5),
      ],
    );
  }

  /// 顶部人物选择器：一键切换不同已排盘的人。
  Widget _buildPersonPicker(List<BirthInfo> history) {
    final activeIdx = _activeHistory.clamp(0, history.length - 1);
    return MjPaperCard(
      key: const ValueKey('comp-person-picker'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.person_pin_circle_outlined,
                size: 16,
                color: MjColors.goldBright,
              ),
              const SizedBox(width: 6),
              Text(
                '当前人物（切换即全页同步）',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 14.5,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _openChartForNew,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '+ 新排盘',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (var i = 0; i < history.length && i < 8; i++)
                MjInkCapsule(
                  label: _historyLabel(history[i]),
                  active: activeIdx == i,
                  onTap: () => setState(() {
                    _activeHistory = i;
                    _klineYear = null;
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 7 大场景横向筛选胶囊，帮新手快速定位想看的内容。
  Widget _buildSectionFilter() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final s in _CompSection.values) ...[
            MjInkCapsule(
              label: s.label,
              active: _section == s,
              onTap: () => setState(() => _section = s),
            ),
            const SizedBox(width: MjGrid.s2),
          ],
        ],
      ),
    );
  }

  /// 人生 K 线卡片（支持紫微/八字/吠陀及拓展体系切换）。
  Widget _buildKLineCard(BirthInfo birth) {
    final kline = _cachedKLine(birth);
    return MjPaperCard(
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '人生 K 线 · 长期起伏趋势',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 16,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '按流年/大运把人生走势画成蜡烛图，切换不同体系对照参考',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              const MjCostBadge(isAi: false),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final sys in const [
                KLineSystem.ziwei,
                KLineSystem.bazi,
                KLineSystem.vedic,
              ])
                MjInkCapsule(
                  label: _klineLabel(sys),
                  active: _system == sys,
                  onTap: () => setState(() {
                    _system = sys;
                    _klineYear = null;
                  }),
                ),
              MjInkCapsule(
                label: _othersOpen ? '更多体系 ▲' : '更多体系 ▼',
                active: _othersOpen,
                onTap: () => setState(() => _othersOpen = !_othersOpen),
              ),
            ],
          ),
          if (_othersOpen) ...[
            const SizedBox(height: MjGrid.s2),
            Wrap(
              spacing: MjGrid.s2,
              runSpacing: MjGrid.s2,
              children: [
                for (final sys in const [
                  KLineSystem.wuyun,
                  KLineSystem.huangji,
                  KLineSystem.yizhang,
                  KLineSystem.numerology,
                ])
                  MjInkCapsule(
                    label: _klineLabel(sys),
                    active: _system == sys,
                    onTap: () => setState(() {
                      _system = sys;
                      _klineYear = null;
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: MjGrid.s3),
          if (kline != null)
            LifeKLineEntry(
              system: _system,
              data: kline,
              selectedYear: _klineYear,
              onYearSelected: (y) => setState(() => _klineYear = y),
            ),
        ],
      ),
    );
  }

  Widget _indexCard(IndexKind kind, BirthInfo birth, bool synastryDone) {
    return _FeatureEntryCard(
      title: kind.label,
      desc: kind.blurb,
      badgeLabel: synastryDone ? '本地免费 · 查看' : '需先完成合盘',
      enabled: synastryDone,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => IndexPage(kind: kind, birth: birth),
        ),
      ),
    );
  }

  Widget _pairGrid(Widget left, Widget right) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: MjGrid.s3),
          Expanded(child: right),
        ],
      );

  String _historyLabel(BirthInfo b) {
    final name = (b.name != null && b.name!.isNotEmpty) ? '${b.name} · ' : '';
    return '$name${b.year}-${b.month}-${b.day}';
  }

  LifeKLineData? _cachedKLine(BirthInfo birth) {
    final stamp =
        '${_system.name}|${birth.year}-${birth.month}-${birth.day}-${birth.hour}-${birth.gender}|${birth.longitude}';
    if (_klineStamp == stamp) return _klineCache;
    _klineStamp = stamp;
    _klineCache = _buildKLine(birth);
    return _klineCache;
  }

  LifeKLineData? _buildKLine(BirthInfo birth) {
    final state = AppScope.read(context);
    try {
      switch (_system) {
        case KLineSystem.ziwei:
          final chart = generateChart(
            birth,
            lunar: state.lunar,
            now: DateTime.now(),
            options: ChartOptions(leapMonth: state.leapPolicy),
          );
          return buildZiweiLifeKLine(chart);
        case KLineSystem.bazi:
          final chart = BaziEngine.build(
            birth,
            lunar: state.lunar,
            now: DateTime.now(),
          );
          return buildBaziLifeKLine(chart);
        case KLineSystem.vedic:
          final chart = VedicEngine.build(
            birth,
            now: DateTime.now(),
            longitude: birth.longitude ?? 104.07,
          );
          return buildVedicLifeKLine(chart);
        case KLineSystem.wuyun:
          return buildWuyunLifeKLine(birth, state.lunar);
        case KLineSystem.huangji:
          return buildHuangjiLifeKLine(birth, state.lunar);
        case KLineSystem.yizhang:
          return buildYiZhangLifeKLine(birth, state.lunar);
        case KLineSystem.numerology:
          return buildNumerologyLifeKLine(birth);
        default:
          final chart = generateChart(
            birth,
            lunar: state.lunar,
            now: DateTime.now(),
            options: ChartOptions(leapMonth: state.leapPolicy),
          );
          return buildZiweiLifeKLine(chart);
      }
    } catch (_) {
      return null;
    }
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading({
    required this.no,
    required this.title,
    required this.desc,
  });

  final String no;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                no,
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 11,
                  letterSpacing: 1.5,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  color: MjColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            desc,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.5,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureEntryCard extends StatelessWidget {
  const _FeatureEntryCard({
    required this.title,
    required this.desc,
    required this.onTap,
    this.isAi = false,
    this.badgeLabel,
    this.enabled = true,
  });

  final String title;
  final String desc;
  final VoidCallback onTap;
  final bool isAi;
  final String? badgeLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: MjPaperCard(
          padding: const EdgeInsets.all(MjGrid.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 15,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  MjCostBadge(isAi: isAi, label: badgeLabel),
                ],
              ),
              const SizedBox(height: MjGrid.s2),
              Text(
                desc,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  height: 1.55,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: MjGrid.s2),
              Text(
                enabled ? '点此查看 →' : '完成前置步骤后解锁',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: enabled ? MjColors.goldBright : MjColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
