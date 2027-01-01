/// /comprehensive — 综合：严格绑定单人已排盘命主的全景档案中心（v2.7.1 吸顶跳转）。
///
/// 设计结构：
/// - 顶部：单人 / 双人合盘切换 + 当前人物选择器 + 吸顶横向胶囊快捷跳转（今日 / 运势 / 性格 / 事业 / 健康 / 开运 / 对照）
/// - 点击胶囊平滑滚到对应板块，滚动时自动高亮当前胶囊
/// - 每个板块默认只展示 1 张核心卡片，次要细节收入「展开更多细节」
library;

import '../ui_kit.dart';

import '../design/tokens.dart';
import '../state/remote_config.dart';
import '../state/ux_copy.dart';
import '../domain/models/cast_history.dart';
import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/lifekline.dart';
import '../engine/lifekline_more.dart';
import '../engine/synthesis.dart';
import '../engine/comprehensive_extras_engine.dart';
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

enum _CompMode { single, couple }

enum _CompJump {
  today('today', '今日'),
  fortune('fortune', '运势'),
  talent('talent', '性格'),
  career('career', '事业'),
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
  _CompMode _mode = _CompMode.single;
  int _activeHistory = 0;
  int? _couplePartner;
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
      subtitle: _mode == _CompMode.couple
          ? L10n.t('双人合盘 · 关系全景', 'Synastry · Relationship overview')
          : L10n.t('单人命盘全景档案', 'Full natal archive'),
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
                _buildModeSwitch(),
                const SizedBox(height: MjGrid.s2),
                if (_mode == _CompMode.single) ...[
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
                ] else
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
                        children: _buildCoupleSections(
                          primary: activeBirth,
                          history: history,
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
                '综合页的每一项分析都严格绑定单个已排盘的人。首次使用只需填出生日期即可排盘，无需注册登录。排好后可在顶部切换单人综合或双人合盘：单人看今日、运势、性格、事业、健康、开运、对照；双人看合盘指数、关系对照与深度合盘。',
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

  Widget _indexCard(IndexKind kind, BirthInfo birth) {
    return _FeatureEntryCard(
      title: kind.label,
      desc: kind.blurb,
      badgeLabel: '本地免费 · 查看',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => IndexPage(kind: kind, birth: birth),
        ),
      ),
    );
  }

  Widget _buildModeSwitch() {
    Widget item(_CompMode mode, String zh, String en, IconData icon) {
      final active = _mode == mode;
      return Expanded(
        child: GestureDetector(
          key: ValueKey(mode == _CompMode.single ? 'comp-mode-single' : 'comp-mode-couple'),
          onTap: () => setState(() {
            _mode = mode;
            _expanded.clear();
            _activeJump.value = _CompJump.today;
            if (_listController.hasClients) _listController.jumpTo(0);
          }),
          child: AnimatedContainer(
            duration: MjMotion.micro,
            curve: MjMotion.softOut,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.pill),
              color: active
                  ? MjColors.goldBright.withValues(alpha: 0.18)
                  : Colors.transparent,
              border: Border.all(
                color: active
                    ? MjColors.goldBright
                    : MjColors.goldLine.withValues(alpha: 0.24),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: active ? MjColors.goldBright : MjColors.textMuted),
                const SizedBox(width: 6),
                Text(
                  L10n.t(zh, en),
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? MjColors.goldBright : MjColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return MjPaperCard(
      key: const ValueKey('comp-mode-switch'),
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          item(_CompMode.single, '单人模式', 'Single', Icons.person_outline_rounded),
          const SizedBox(width: 8),
          item(_CompMode.couple, '双人合盘', 'Couple', Icons.favorite_border_rounded),
        ],
      ),
    );
  }

  List<Widget> _buildCoupleSections({
    required BirthInfo primary,
    required List<BirthInfo> history,
  }) {
    final others = <int>[
      for (var i = 0; i < history.length; i++)
        if (i != _activeHistory.clamp(0, history.length - 1)) i,
    ];
    if (others.isEmpty) {
      return [
        _GroupHeading(title: '双人合盘'),
        MjPaperCard(
          key: const ValueKey('comp-couple-empty'),
          padding: const EdgeInsets.all(MjGrid.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '还需要另一张命盘',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 16,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '双人合盘至少需要两张已排盘的命盘：先在「紫微合盘」录入伴侣、亲友或合作方的生辰，或再为另一位新排一张盘。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  height: 1.65,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              MjPillButton(
                label: '去紫微合盘录入另一位 →',
                expand: true,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HemingPage()),
                ),
              ),
            ],
          ),
        ),
      ];
    }
    final partnerIdx = (_couplePartner != null && others.contains(_couplePartner))
        ? _couplePartner!
        : others.first;
    final partner = history[partnerIdx];
    final match = ComprehensiveExtrasEngine.buildQuickPairMatch(primary, partner);
    final chartA = generateChart(
      primary,
      lunar: AppScope.read(context).lunar,
      now: DateTime.now(),
      options: ChartOptions(leapMonth: AppScope.read(context).leapPolicy),
    );
    final chartB = generateChart(
      partner,
      lunar: AppScope.read(context).lunar,
      now: DateTime.now(),
      options: ChartOptions(leapMonth: AppScope.read(context).leapPolicy),
    );
    final indicesA = {
      for (final k in IndexKind.values) k: buildIndex(chart: chartA, kind: k),
    };
    final indicesB = {
      for (final k in IndexKind.values) k: buildIndex(chart: chartB, kind: k),
    };
    final elA = ComprehensiveExtrasEngine.buildFiveElementsBalance(primary);
    final elB = ComprehensiveExtrasEngine.buildFiveElementsBalance(partner);
    final complement = (match.score - 72);
    int pairScore(IndexKind k, {int bonus = 0}) {
      final a = indicesA[k]!.score;
      final b = indicesB[k]!.score;
      return ((a + b) / 2 + bonus).round().clamp(5, 98);
    }
    final pairCards = <(String, int, String)>[
      ('缘分合盘指数', pairScore(IndexKind.affinity, bonus: complement ~/ 3), '综合双方夫妻宫、福德宫与五行吸引度'),
      ('默契指数', match.score.clamp(5, 98), match.elementNote),
      ('互补指数', (60 + (elA.strongest == elB.weakest || elB.strongest == elA.weakest ? 28 : (elA.dayMasterElement == elB.dayMasterElement ? 14 : 10)) + (match.score >= 80 ? 6 : 2)).clamp(5, 98), '甲喜${elA.favorableElement} · 乙喜${elB.favorableElement}，看双方五行能否互相补位'),
      ('稳定指数', pairScore(IndexKind.reunion, bonus: complement ~/ 4), '综合双方夫妻、命宫与福德，评估长期相处的稳定度'),
    ];
    return [
      _buildCouplePairPicker(history, primary, partnerIdx, others),
      const SizedBox(height: MjGrid.s3),
      _GroupHeading(title: '双人合盘总览'),
      MjPaperCard(
        key: const ValueKey('comp-couple-hero'),
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${match.score}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 40,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: MjColors.goldBright,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    '/ 100 · ${match.level}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(Icons.favorite_rounded, color: MjColors.goldBright, size: 20),
              ],
            ),
            const SizedBox(height: MjGrid.s3),
            Text(
              match.harmonyPoint,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 14,
                height: 1.6,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              match.tip,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                height: 1.65,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              key: const ValueKey('comp-couple-open-heming'),
              label: '进入紫微合盘 · 深度双人分析 →',
              expand: true,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const HemingPage()),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: MjGrid.s4),
      _GroupHeading(title: '合盘指数'),
      for (var i = 0; i < pairCards.length; i += 2) ...[
        _pairGrid(
          _coupleIndexTile(pairCards[i]),
          i + 1 < pairCards.length
              ? _coupleIndexTile(pairCards[i + 1])
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: MjGrid.s3),
      ],
      _GroupHeading(title: '双方六类关系指数对照'),
      MjPaperCard(
        key: const ValueKey('comp-couple-index-board'),
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('指数', style: _miniHeader())),
                SizedBox(width: 46, child: Text('甲方', textAlign: TextAlign.center, style: _miniHeader())),
                SizedBox(width: 46, child: Text('乙方', textAlign: TextAlign.center, style: _miniHeader())),
                const SizedBox(width: 46),
              ],
            ),
            const SizedBox(height: 6),
            for (final k in IndexKind.values) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            k.label,
                            style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 13,
                              color: MjColors.textPrimary,
                            ),
                          ),
                          Text(
                            k.blurb,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10,
                              height: 1.4,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _indexScoreChip(indicesA[k]!.score, () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => IndexPage(kind: k, birth: primary)),
                    )),
                    _indexScoreChip(indicesB[k]!.score, () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => IndexPage(kind: k, birth: partner)),
                    )),
                    SizedBox(
                      width: 46,
                      child: Text(
                        '${((indicesA[k]!.score + indicesB[k]!.score) / 2).round()}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(color: MjColors.goldLine.withValues(alpha: 0.12), height: 1),
            ],
            const SizedBox(height: 6),
            Text(
              '甲方 / 乙方为各自命盘的关系指数，最右列为双方平均参考分；点击分数可查看指数详情。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5,
                height: 1.55,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: MjGrid.s4),
      _GroupHeading(title: '深度合盘与延伸'),
      _FeatureEntryCard(
        title: '紫微合盘 · 深度双人关系',
        desc: '把两张命盘叠在一起，看夫妻宫、福德宫与四化如何互相触发（可继续 AI 解读）',
        badgeLabel: '本地免费 · 可选 AI',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const HemingPage()),
        ),
      ),
      const SizedBox(height: MjGrid.s3),
      _pairGrid(
        _FeatureEntryCard(
          title: '命定三人',
          desc: '按大限给夫妻宫打分，挑出人生三个关键关系窗口期',
          badgeLabel: '本地免费 · 查看',
          onTap: () => _openSynthesis(primary, SynthKind.encounters),
        ),
        _FeatureEntryCard(
          title: '命理体检',
          desc: '健康、关系、事业、财务四维打分与弱宫提醒',
          badgeLabel: '本地免费 · 查看',
          onTap: () => _openSynthesis(primary, SynthKind.checkup),
        ),
      ),
      const SizedBox(height: MjGrid.s4),
      _buildDisclaimer(),
    ];
  }

  TextStyle _miniHeader() => TextStyle(
        fontFamily: MjFont.mono,
        fontSize: 9,
        letterSpacing: 1.2,
        color: MjColors.textMuted,
      );

  Widget _indexScoreChip(int score, VoidCallback onTap) {
    return SizedBox(
      width: 46,
      child: Center(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.pill),
              color: MjColors.goldBright.withValues(alpha: 0.12),
              border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.25)),
            ),
            child: Text(
              '$score',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: MjColors.goldBright,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _coupleIndexTile((String, int, String) data) {
    final (label, score, desc) = data;
    return MjPaperCard(
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$score',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 26,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '/100',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 10,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 13.5,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            desc,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              height: 1.5,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCouplePairPicker(
    List<BirthInfo> history,
    BirthInfo primary,
    int partnerIdx,
    List<int> others,
  ) {
    return MjPaperCard(
      key: const ValueKey('comp-couple-pickers'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.favorite_border_rounded, size: 16, color: MjColors.goldBright),
              const SizedBox(width: 6),
              Text(
                '选择合盘双方',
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
          const SizedBox(height: 8),
          Text('甲方', style: TextStyle(fontFamily: MjFont.sans, fontSize: 11, color: MjColors.textMuted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < history.length && i < 8; i++)
                MjInkCapsule(
                  label: _historyLabel(history[i]),
                  active: _activeHistory.clamp(0, history.length - 1) == i,
                  onTap: () => setState(() {
                    _activeHistory = i;
                    if (_couplePartner == i) _couplePartner = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text('乙方', style: TextStyle(fontFamily: MjFont.sans, fontSize: 11, color: MjColors.textMuted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in others.take(8))
                MjInkCapsule(
                  label: _historyLabel(history[i]),
                  active: partnerIdx == i,
                  onTap: () => setState(() => _couplePartner = i),
                ),
            ],
          ),
        ],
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
