/// /comprehensive — 综合：严格绑定单人已排盘命主的全景档案中心（v2.7.1 吸顶跳转）。
///
/// 设计结构：
/// - 顶部：当前人物选择器 + 吸顶横向胶囊快捷跳转（今日 / 运势 / 性格 / 事业 / 感情 / 健康 / 开运 / 对照）
/// - 点击胶囊平滑滚到对应板块，滚动时自动高亮当前胶囊
/// - 每个板块默认只展示 1 张核心卡片，次要细节收入「展开更多细节」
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
import '../state/l10n.dart';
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

enum _CompJump {
  today('today', '今日'),
  fortune('fortune', '运势'),
  talent('talent', '性格'),
  career('career', '事业'),
  love('love', '感情'),
  health('health', '健康'),
  lucky('lucky', '开运'),
  compare('compare', '对照');

  const _CompJump(this.id, this.label);
  final String id;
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
  List<CastHistoryEntry> _recentCasts = const [];
  String? _castScope;

  final ValueNotifier<_CompJump> _activeJump =
      ValueNotifier<_CompJump>(_CompJump.today);
  final Set<_CompJump> _expanded = <_CompJump>{};
  bool _jumpLock = false;

  final ScrollController _listController = ScrollController();
  final ScrollController _jumpBarController = ScrollController();

  late final Map<_CompJump, GlobalKey> _sectionKeys = {
    for (final j in _CompJump.values) j: GlobalKey(),
  };
  late final Map<_CompJump, GlobalKey> _capsuleKeys = {
    for (final j in _CompJump.values) j: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    _listController.addListener(_onListScroll);
  }

  @override
  void dispose() {
    _listController.removeListener(_onListScroll);
    _listController.dispose();
    _jumpBarController.dispose();
    _activeJump.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncCastScope();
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

  void _syncCastScope() {
    final scope = AppScope.maybeOf(context)?.user?.id ?? 'guest';
    if (scope == _castScope) return;
    _castScope = scope;
    _loadRecentCasts(scope);
  }

  Future<void> _loadRecentCasts(String scope) async {
    try {
      final list = await HistoryStore.load(scope: scope);
      if (!mounted) return;
      setState(() => _recentCasts = list.take(5).toList(growable: false));
    } catch (_) {}
  }

  void _onListScroll() {
    if (_jumpLock || !_listController.hasClients) return;
    _syncSpy();
  }

  void _syncSpy() {
    _CompJump? hit;
    // 取「顶部已越过探测线」的最后一个板块，作为当前高亮。
    const probe = 168.0;
    for (final j in _CompJump.values) {
      final ctx = _sectionKeys[j]?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= probe) hit = j;
    }
    // 滚动监听只更新高亮胶囊（ValueNotifier），不重建整页，也不在滑动中
    // 反向滚动胶囊栏——这是综合页「一卡一卡」的主因。
    if (hit != null && hit != _activeJump.value) {
      _activeJump.value = hit;
    }
  }

  void _ensureCapsuleVisible(_CompJump j) {
    final ctx = _capsuleKeys[j]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.45,
      duration: MjMotion.micro,
      curve: MjMotion.softOut,
    );
  }

  Future<void> _jumpTo(_CompJump j) async {
    _activeJump.value = j;
    _jumpLock = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _ensureCapsuleVisible(j);
      final ctx = _sectionKeys[j]?.currentContext;
      if (ctx != null && ctx.mounted) {
        try {
          await Scrollable.ensureVisible(
            ctx,
            alignment: 0.0,
            duration: MjMotion.panel,
            curve: MjMotion.appleEase,
          );
        } catch (_) {}
      }
      if (mounted) _jumpLock = false;
    });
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
    _syncCastScope();
    final history = state.history;
    final synastryDone = state.synastryDone;
    final activeBirth = history.isEmpty
        ? null
        : history[_activeHistory.clamp(0, history.length - 1)];
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    return MjPageShell(
      title: L10n.t('综合', 'Overview'),
      subtitle: L10n.t('单人命盘全景档案', 'Full natal archive'),
      scroll: activeBirth == null,
      child: activeBirth == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildEmptyState(),
                _buildDisclaimer(),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPersonPicker(history),
                const SizedBox(height: MjGrid.s2),
                _buildJumpBar(),
                const SizedBox(height: MjGrid.s2),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _listController,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: EdgeInsets.only(
                      bottom: MjGrid.s12 + 76 + bottomInset,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _buildSections(
                        birth: activeBirth,
                        history: history,
                        synastryDone: synastryDone,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  List<Widget> _buildSections({
    required BirthInfo birth,
    required List<BirthInfo> history,
    required bool synastryDone,
  }) {
    final todayOn =
        RemoteConfigService.instance.config.feature('comprehensive.todayOverview') &&
            RemoteConfigService.instance.config.uiModules
                .sectionEnabled('todayOverview');

    return [
      _sectionWrap(
        _CompJump.today,
        title: '今日',
        core: todayOn
            ? TodayOverviewCard(birth: birth)
            : const SizedBox.shrink(),
      ),
      _sectionWrap(
        _CompJump.fortune,
        title: '运势',
        core: AnnualAndMonthlyCard(
          birth: birth,
          onAskAi: (q) => _askAiForBirth(birth, q),
        ),
        extrasBuilder: () => [
          _buildKLineCard(birth),
          const SizedBox(height: MjGrid.s3),
          WeeklyReminderCard(birth: birth),
        ],
      ),
      _sectionWrap(
        _CompJump.talent,
        title: '性格',
        core: FiveElementsRadarCard(birth: birth),
        extrasBuilder: () => [
          _pairGrid(
            _FeatureEntryCard(
              title: '天赋脑图',
              desc: '按命盘拆出六类核心能力，并附上对应星曜依据（白话说明）',
              isAi: false,
              onTap: () => _openSynthesis(birth, SynthKind.talent),
            ),
            _FeatureEntryCard(
              title: '前世剧场',
              desc: '以命宫、福德、迁移星曜为文学母题的三幕故事（虚构娱乐）',
              isAi: false,
              onTap: () => _openSynthesis(birth, SynthKind.theatre),
            ),
          ),
        ],
      ),
      _sectionWrap(
        _CompJump.career,
        title: '事业',
        core: CareerWealthCard(
          birth: birth,
          onAskAi: (q) => _askAiForBirth(birth, q),
        ),
      ),
      _sectionWrap(
        _CompJump.love,
        title: '感情',
        core: QuickPairMatchCard(
          primary: birth,
          allBirths: history,
          onOpenHeming: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const HemingPage()),
          ),
        ),
        extrasBuilder: () => [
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
            _indexCard(IndexKind.affinity, birth, synastryDone),
            _indexCard(IndexKind.reunion, birth, synastryDone),
          ),
          const SizedBox(height: MjGrid.s3),
          _pairGrid(
            _indexCard(IndexKind.business, birth, synastryDone),
            _indexCard(IndexKind.friend, birth, synastryDone),
          ),
          const SizedBox(height: MjGrid.s3),
          _FeatureEntryCard(
            title: '命定三人',
            desc: '按大限给夫妻宫打分，挑出人生三个关键关系窗口期',
            isAi: false,
            onTap: () => _openSynthesis(birth, SynthKind.encounters),
          ),
        ],
      ),
      _sectionWrap(
        _CompJump.health,
        title: '健康',
        core: HealthRhythmCard(birth: birth),
        extrasBuilder: () => [
          _FeatureEntryCard(
            title: '命理体检',
            desc: '健康、关系、事业、财务四维打分与弱宫提醒',
            isAi: false,
            onTap: () => _openSynthesis(birth, SynthKind.checkup),
          ),
        ],
      ),
      _sectionWrap(
        _CompJump.lucky,
        title: '开运',
        core: LuckyAndAuspiciousCard(birth: birth),
        extrasBuilder: () => [
          _FeatureEntryCard(
            title: '旺运地图',
            desc: '结合八宅命卦与八字喜用，给出床位与书桌方位建议',
            isAi: false,
            onTap: () => _openSynthesis(birth, SynthKind.atlas),
          ),
        ],
      ),
      _sectionWrap(
        _CompJump.compare,
        title: '对照',
        core: MultiMethodCompareCard(
          birth: birth,
          recentCasts: _recentCasts,
        ),
        extrasBuilder: () => [
          ComprehensiveInsightCards(
            birth: birth,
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
        ],
      ),
      const SizedBox(height: MjGrid.s4),
      _buildDisclaimer(),
    ];
  }

  Widget _sectionWrap(
    _CompJump jump, {
    required String title,
    required Widget core,
    List<Widget> Function()? extrasBuilder,
  }) {
    return KeyedSubtree(
      key: _sectionKeys[jump],
      child: Padding(
        padding: const EdgeInsets.only(bottom: MjGrid.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _GroupHeading(title: title),
            core,
            if (extrasBuilder != null) _fold(jump, extrasBuilder),
          ],
        ),
      ),
    );
  }

  Widget _fold(_CompJump id, List<Widget> Function() extrasBuilder) {
    final open = _expanded.contains(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: MjGrid.s2),
        Center(
          child: MjInkCapsule(
            key: ValueKey('comp-expand-${id.id}'),
            label: open
                ? L10n.t('收起细节', 'Collapse')
                : L10n.t('展开更多细节', 'Show more'),
            active: open,
            onTap: () => setState(() {
              if (open) {
                _expanded.remove(id);
              } else {
                _expanded.add(id);
              }
            }),
          ),
        ),
        // 折叠时不构建细节子树：避免 走势线、合参等重计算卡片在后台白算。
        if (open)
          Padding(
            padding: const EdgeInsets.only(top: MjGrid.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: extrasBuilder(),
            ),
          ),
      ],
    );
  }

  Widget _buildDisclaimer() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
    );
  }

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
              Text(
                '先有一张命盘，解锁专属综合档案',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  height: 1.35,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              Text(
                '综合页的每一项分析都严格绑定单个已排盘的人。首次使用只需填出生日期即可排盘，无需注册登录。排好后可按今日、运势、性格、事业、感情、健康、开运、对照八个板块查看。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  height: 1.65,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: MjGrid.s4),
              for (final item in const [
                '今日 · 当天提要',
                '运势 · 年度走势',
                '性格 · 五行与气质',
                '事业 · 工作与财运',
                '感情 · 关系快测',
                '健康 · 作息提醒',
                '开运 · 吉日与幸运提示',
                '对照 · 多术数印证',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s1),
                  child: Text(
                    '· $item',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.55,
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

  /// 吸顶横向胶囊快捷跳转栏。
  Widget _buildJumpBar() {
    return Container(
      key: const ValueKey('comp-jump-bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s2,
        vertical: MjGrid.s2,
      ),
      decoration: BoxDecoration(
        color: MjColors.surfaceFloating,
        borderRadius: BorderRadius.circular(MjRadius.inner),
        border: Border.all(color: MjColors.hairline, width: 1),
      ),
      child: SingleChildScrollView(
        controller: _jumpBarController,
        scrollDirection: Axis.horizontal,
        child: ValueListenableBuilder<_CompJump>(
          valueListenable: _activeJump,
          builder: (context, active, _) => Row(
            children: [
              for (final j in _CompJump.values) ...[
                KeyedSubtree(
                  key: _capsuleKeys[j],
                  child: MjInkCapsule(
                    key: ValueKey('comp-jump-${j.id}'),
                    label: L10n.auto(j.label),
                    active: active == j,
                    onTap: () => _jumpTo(j),
                  ),
                ),
                if (j != _CompJump.values.last) const SizedBox(width: MjGrid.s2),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 人生走势线卡片（支持紫微/八字/吠陀及拓展体系切换）。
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
                      '人生走势线 · 长期起伏趋势',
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
  const _GroupHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s2),
      child: Text(
        L10n.auto(title),
        style: TextStyle(
          fontFamily: MjFont.serif,
          fontSize: 18,
          height: 1.25,
          color: MjColors.textPrimary,
        ),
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
