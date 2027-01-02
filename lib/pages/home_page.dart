/// 主页。
///
/// 2026-12-17 改版（v1.7.5）：
/// - 删除「三盘与全部术数」按钮；
/// - 01 三盘立命（三行索引，不是圆盘）；
/// - 02 模型介绍（七档速览，点开完整模型介绍页）；
/// - 03 排盘记录：显示全部排盘记录（含起课记录），支持按名字搜索、单条删除；
/// - 禁止：大圆盘、星空、重复入口、文字被挡。
library;

import '../ui_kit.dart';

import '../data/catalog.dart';
import '../state/remote_config.dart';
import '../state/ux_copy.dart';
import '../widgets/onboarding_tip.dart';
import '../widgets/remote_announcements.dart';
import '../design/tokens.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import '../state/l10n.dart';
import '../state/stores.dart';
import 'ai_history_page.dart';
import 'almanac_home_card.dart';
import 'auth_page.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/page_shell.dart';
import '../widgets/session_expired_banner.dart';
import '../widgets/surface.dart';
import 'model_intro_page.dart';
import 'trash_page.dart';
import 'methods/method_pages.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onStartChart,
    required this.onOpenCatalog,
    required this.onOpenMainChart,
    required this.onOpenRoute,
    this.lastBirth,
    this.lastCast,
    this.onOpenLastChart,
  });

  /// 开始排盘（默认紫微）
  final VoidCallback onStartChart;

  /// 打开术数目录（Tab 2）
  final VoidCallback onOpenCatalog;

  /// 按 kind 打开主盘：'ziwei' | 'bazi' | 'vedic'
  final ValueChanged<String> onOpenMainChart;

  /// 打开任意命类（按网页端路由字符串分派：专属页或工作台）
  final ValueChanged<String> onOpenRoute;

  /// 上次排盘的完整出生信息，用于一键复现
  final BirthInfo? lastBirth;

  /// 上次排盘摘要；null 表示没有
  final String? lastCast;

  /// 用某条出生信息直接复现命盘
  final ValueChanged<BirthInfo>? onOpenLastChart;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ValueNotifier<double> _scrollProgress = ValueNotifier<double>(0.0);

  @override
  void dispose() {
    _scrollProgress.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final next = (notification.metrics.pixels / 160.0).clamp(0.0, 1.0);
    if ((next - _scrollProgress.value).abs() >= 0.008 ||
        (next == 0.0 && _scrollProgress.value != 0.0) ||
        (next == 1.0 && _scrollProgress.value != 1.0)) {
      _scrollProgress.value = next;
    }
    return false;
  }


  List<Widget> _homeModules() {
    final mods = RemoteConfigService.instance.config.uiModules;
    final order = mods.homeSections.isEmpty
        ? MjUiModulesConfig.kDefaultHomeSections
        : mods.homeSections;
    final seen = <String>{};
    final ids = <String>[
      for (final id in order)
        if (seen.add(id)) id,
    ];
    for (final id in MjUiModulesConfig.kDefaultHomeSections) {
      if (seen.add(id)) ids.add(id);
    }
    final out = <Widget>[];
    var numbered = 0;
    String nextIndex() {
      numbered += 1;
      return numbered.toString().padLeft(2, '0');
    }
    for (final id in ids) {
      if (!mods.homeSectionEnabled(id)) continue;
      switch (id) {
        case 'announcements':
          out.add(const MjRemoteAnnouncements(placement: 'home'));
        case 'start':
          out.add(MjPillButton(
            label: '开始排盘',
            icon: Icons.auto_awesome_outlined,
            expand: true,
            onPressed: widget.onStartChart,
          ));
          out.add(const SizedBox(height: MjGrid.s4));
        case 'onboarding':
          out.add(MjOnboardingTip(
            hintKey: 'home_welcome',
            title: MjUxCopy.homeGuideTitle,
            body: MjUxCopy.homeGuideBody,
          ));
          out.add(const SizedBox(height: MjGrid.s6));
        case 'almanac':
          out.add(const AlmanacHomeCard());
          out.add(const SizedBox(height: MjGrid.s8));
        case 'pans':
          out.add(MjSectionTitle(index: nextIndex(), title: '三盘立命'));
          out.add(const SizedBox(height: MjGrid.s4));
          out.add(_ThreePans(
            onOpen: widget.onOpenMainChart,
            onOpenRoute: widget.onOpenRoute,
          ));
          out.add(const SizedBox(height: MjGrid.s8));
        case 'modelIntro':
          out.add(MjSectionTitle(index: nextIndex(), title: '模型介绍'));
          out.add(const SizedBox(height: MjGrid.s4));
          out.add(const _ModelIntro());
          out.add(const SizedBox(height: MjGrid.s8));
        case 'records':
          out.add(_RecordsSection(
            onOpenBirth: (b) => widget.onOpenLastChart?.call(b),
          ));
          out.add(const SizedBox(height: MjGrid.s3));
          out.add(_HomeAiHistoryEntry());
          out.add(const SizedBox(height: MjGrid.s10));
        case 'craftNote':
          out.add(const _CraftNote());
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return MjAmbientBackdrop(
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: RefreshIndicator(
                  color: MjColors.goldBright,
                  backgroundColor: MjColors.inkRaised,
                  edgeOffset: 88,
                  onRefresh: () =>
                      RemoteConfigService.instance.refresh(force: true),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      MjGrid.s4,
                      92,
                      MjGrid.s4,
                      MediaQuery.of(context).viewPadding.bottom + 136,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SessionExpiredBanner(
                          onRelogin: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AuthPage(),
                              ),
                            );
                          },
                        ),
                        const _Hero(),
                        const SizedBox(height: MjGrid.s5),
                        ListenableBuilder(
                          listenable: RemoteConfigService.instance,
                          builder: (context, _) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _homeModules(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: MjFloatingDiscNav(
                title: '墨荆',
                subtitle: '三盘立命 · 术数排盘',
                showBackButton: false,
                scrollProgress: _scrollProgress,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// 首屏英雄卡：简约东方留白画轴，去繁就简，主次分明。
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return MjGlassPanel(
      radius: MjRadius.outer,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
      tinted: true,
      tint: MjColors.goldLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '墨荆',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 34,
                  height: 1.1,
                  color: MjColors.textPrimary,
                  letterSpacing: 3.0,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  color: MjColors.surfaceSubtle,
                  border: Border.all(color: MjColors.hairline, width: 1),
                ),
                child: Text(
                  MjColors.isLight ? '宣纸 · 原生术数引擎' : '墨韵 · 原生术数引擎',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    letterSpacing: 0.6,
                    color: MjColors.goldBright,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
          const MjHairLine(opacity: 0.28),
          const SizedBox(height: MjGrid.s4),
          Text(
            '以历法为骨，以星曜为血。\n'
            '三盘立命，一以贯之。',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 17,
              height: 1.75,
              color: MjColors.textPrimary,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            '紫微斗数、子平八字、吠陀占星三套体系，'
            '与三十余门术数同在本地推算——不联网亦可得盘，'
            '每一处结论都可回溯到它所依据的条文。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 三盘立命：紫微斗数 / 四柱八字 / 吠陀占星 三张主盘直接入口 + 其他命类折叠。
class _ThreePans extends StatefulWidget {
  const _ThreePans({required this.onOpen, required this.onOpenRoute});

  final ValueChanged<String> onOpen;
  final ValueChanged<String> onOpenRoute;

  @override
  State<_ThreePans> createState() => _ThreePansState();
}

class _ThreePansState extends State<_ThreePans> {
  bool _othersOpen = false;

  static const Set<String> _mainIds = {
    'east-ming-ziwei',
    'east-ming-bazi',
    'west-ming-vedic',
  };

  static _PanItem get _ziwei => _PanItem(
    kind: 'ziwei',
    ordinal: '01',
    name: '紫微斗数',
    latin: 'ZI WEI DOU SHU',
    brief: '十二宫 · 十四主星 · 四化飞星，一屏看尽命盘格局',
    accent: MjColors.goldBright,
  );

  static _PanItem get _bazi => _PanItem(
    kind: 'bazi',
    ordinal: '02',
    name: '四柱八字',
    latin: 'BA ZI · FOUR PILLARS',
    brief: '年月日时四柱 · 十神 · 大运流年，看五行喜忌与人生节奏',
    accent: MjColors.goldLine,
  );

  static _PanItem get _vedic => _PanItem(
    kind: 'vedic',
    ordinal: '03',
    name: '吠陀占星',
    latin: 'VEDIC ASTROLOGY',
    brief: '恒星黄道 · 二十七宿 · 星宿大运，西玄命理的另一套坐标',
    accent: MjColors.goldBright,
  );

  /// 其余命类（东玄 / 西玄），按目录顺序
  List<MjSystemEntry> get _others => [
    for (final e in kSystems)
      if (e.pillar == MjPillar.ming && !_mainIds.contains(e.id)) e,
  ];

  @override
  Widget build(BuildContext context) {
    final others = _others;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          L10n.t('三张主盘，点一下就能开排；其余命类收在「更多命类」里。', 'Three core charts, one tap to start; more methods live under More.'),
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11.5,
            height: 1.6,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        _PanRow(item: _ziwei, onTap: () => widget.onOpen(_ziwei.kind)),
        const SizedBox(height: MjGrid.s2),
        _PanRow(item: _bazi, onTap: () => widget.onOpen(_bazi.kind)),
        const SizedBox(height: MjGrid.s2),
        _PanRow(item: _vedic, onTap: () => widget.onOpen(_vedic.kind)),
        const SizedBox(height: MjGrid.s3),
        _PanRow(
          item: _PanItem(
            kind: 'others',
            ordinal: '+',
            name: _othersOpen ? '更多命类 · 收起' : '更多命类 · ${others.length} 门',
            latin: 'MORE METHODS',
            brief: '七政四余、河洛、黄极、姓名学等东玄与西玄命类，点开选择',
            accent: MjColors.goldLine,
          ),
          onTap: () => setState(() => _othersOpen = !_othersOpen),
        ),
        if (_othersOpen) ...[
          const SizedBox(height: MjGrid.s2),
          for (final e in others)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _OtherRow(
                entry: e,
                onTap: e.route == null
                    ? null
                    : () => widget.onOpenRoute(e.route!),
              ),
            ),
        ],
      ],
    );
  }
}

/// 「其他」里的一行：名称 + 传统/分组 + 简介
class _OtherRow extends StatelessWidget {
  const _OtherRow({required this.entry, this.onTap});

  final MjSystemEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          border: Border.all(color: MjColors.goldLine.withAlpha(0x22)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${traditionName(entry.tradition)} · ${entry.group}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 16, color: MjColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _PanItem {
  const _PanItem({
    required this.kind,
    required this.ordinal,
    required this.name,
    required this.latin,
    required this.brief,
    required this.accent,
  });

  final String kind;
  final String ordinal;
  final String name;
  final String latin;
  final String brief;
  final Color accent;
}

/// 单行索引：左序号 / 中名称与说明 / 右箭头。行高固定，不因文字长短跳动。
class _PanRow extends StatelessWidget {
  const _PanRow({required this.item, required this.onTap});

  final _PanItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s5,
        vertical: MjGrid.s4,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              item.ordinal,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: MjFont.h,
                height: 1,
                color: item.accent,
              ),
            ),
          ),
          const SizedBox(width: MjGrid.s3),
          Container(
            width: 1,
            height: 34,
            color: MjColors.goldLine.withAlpha(0x33),
          ),
          const SizedBox(width: MjGrid.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 19,
                          height: 1.2,
                          color: MjColors.textPrimary,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: MjGrid.s2),
                    Flexible(
                      child: Text(
                        item.latin,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 8.5,
                          letterSpacing: 1.1,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  item.brief,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.tiny,
                    height: 1.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: MjGrid.s2),
          Icon(
            Icons.chevron_right,
            size: 18,
            color: item.accent.withValues(alpha: 0.7),
          ),
        ],
      ),
    );
  }
}

/// 02 模型介绍：七档速览卡片，点开完整介绍页。
class _ModelIntro extends StatelessWidget {
  const _ModelIntro();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RemoteConfigService.instance,
      builder: (context, _) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    return MjGlassCard(
      tint: MjColors.liquidGold,
      padding: const EdgeInsets.all(MjGrid.s5),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const ModelIntroPage())),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: MjColors.goldLine.withValues(alpha: 0.10),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '模',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: Text(
                  RemoteConfigService.instance.config.homeIntroTitle,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 17,
                    letterSpacing: 1,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: MjColors.goldLine),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            RemoteConfigService.instance.config.homeIntroBody,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.8,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in RemoteConfigService.instance.config.modelTiers)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.pill),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Text(
                    '${t.seal} ${t.name}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '查看全部模型 →',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.goldBright,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 03 排盘记录：全部排盘记录（出生档案 + 起课记录），可搜索名字，可单条删除。
class _RecordsSection extends StatefulWidget {
  const _RecordsSection({required this.onOpenBirth});

  final ValueChanged<BirthInfo> onOpenBirth;

  @override
  State<_RecordsSection> createState() => _RecordsSectionState();
}

class _RecordsSectionState extends State<_RecordsSection> {
  static const _tagPresets = ['本人', '家人', '朋友', '案例'];

  final _search = TextEditingController();
  String _query = '';
  String _filter = 'all';
  String? _scope;
  Future<List<CastHistoryEntry>>? _castsFuture;

  /// 批量管理：是否处于多选模式 + 已勾选的记录 key
  bool _selecting = false;
  final Set<String> _selected = {};

  /// 起课记录回收站条数（命盘回收站条数由 AppState 通知刷新）
  int _castTrashCount = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context).user?.id ?? 'guest';
    if (_scope != scope || _castsFuture == null) {
      _scope = scope;
      _castsFuture = HistoryStore.load(scope: scope);
      _loadCastTrashCount();
    }
  }

  Future<void> _loadCastTrashCount() async {
    try {
      final list = await HistoryStore.loadTrash(scope: _scope ?? 'guest');
      if (!mounted) return;
      setState(() => _castTrashCount = list.length);
    } catch (_) {
      // 测试/异常环境拿不到本地存储时按空回收站处理，不影响主页渲染
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _dateOf(BirthInfo b) =>
      '${b.year}-${b.month.toString().padLeft(2, '0')}-'
      '${b.day.toString().padLeft(2, '0')} · ${b.gender == 'male' ? '男' : '女'}'
      '${b.city != null && b.city!.isNotEmpty ? ' · ${b.city}' : ''}';

  String _keyOfBirth(BirthInfo b) =>
      'b:${b.year}-${b.month}-${b.day}-${b.hour}-${b.gender}';

  String _keyOfCast(CastHistoryEntry c) => 'c:${c.method}|${c.at}';

  String _kindOfBirth(AppState state, BirthInfo b) {
    final kind = state.birthKind(b);
    if (kind.isNotEmpty) return kind;
    return 'ziwei';
  }

  String _kindLabel(String kind) => switch (kind) {
    'bazi' => '八字',
    'vedic' => '吠陀',
    'heming' => '合盘',
    'ziwei' => '紫微',
    _ => '命盘',
  };

  bool _birthMatchesFilter(AppState state, BirthInfo b) {
    final kind = _kindOfBirth(state, b);
    return switch (_filter) {
      'ziwei' => kind == 'ziwei' || kind == 'heming',
      'bazi' => kind == 'bazi',
      'vedic' => kind == 'vedic',
      'pinned' => state.isBirthPinned(b),
      'other' => false,
      _ => true,
    };
  }

  bool _castMatchesFilter(CastHistoryEntry c) {
    return switch (_filter) {
      'pinned' => c.pinned,
      'other' => true,
      'ziwei' || 'bazi' || 'vedic' => false,
      _ => true,
    };
  }

  Future<void> _toggleBirthPin(BirthInfo b) async {
    await AppScope.of(context).toggleBirthPin(b);
  }

  Future<void> _toggleCastPin(CastHistoryEntry c) async {
    await HistoryStore.togglePin(c, scope: _scope ?? 'guest');
    await _reloadCasts();
  }

  Future<void> _editBirthTag(BirthInfo b) async {
    final state = AppScope.of(context);
    final next = await _pickTag(state.birthTag(b));
    if (next == null || !mounted) return;
    await state.setBirthTag(b, next);
  }

  Future<void> _editCastTag(CastHistoryEntry c) async {
    final next = await _pickTag(c.tag);
    if (next == null || !mounted) return;
    await HistoryStore.setTag(c, next, scope: _scope ?? 'guest');
    await _reloadCasts();
  }

  Future<String?> _pickTag(String current) async {
    final custom = TextEditingController(
      text: _tagPresets.contains(current) ? '' : current,
    );
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) {
        var selected = current;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            backgroundColor: MjColors.dialogFace,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: MjColors.goldLine.withValues(alpha: 0.28),
              ),
            ),
            title: Text(
              '分组标签',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 17,
                color: MjColors.textPrimary,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _tagPresets)
                      GestureDetector(
                        onTap: () => setLocal(() => selected = t),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(MjRadius.pill),
                            color: selected == t
                                ? MjColors.goldBright.withValues(alpha: 0.16)
                                : null,
                            border: Border.all(
                              color: selected == t
                                  ? MjColors.goldBright
                                  : MjColors.goldLine.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            t,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12.5,
                              color: selected == t
                                  ? MjColors.goldBright
                                  : MjColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: custom,
                  onChanged: (v) => setLocal(() => selected = v.trim()),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    color: MjColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '或输入自定义标签',
                    hintStyle: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(''),
                child: Text(
                  '清除',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(
                  '取消',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(selected),
                child: Text(
                  '保存',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    custom.dispose();
    return picked;
  }

  Future<void> _reloadCasts() async {
    final scope = _scope ?? 'guest';
    try {
      final casts = await HistoryStore.load(scope: scope);
      final trash = await HistoryStore.loadTrash(scope: scope);
      if (!mounted) return;
      setState(() {
        _castsFuture = Future.value(casts);
        _castTrashCount = trash.length;
      });
    } catch (_) {
      // 本地存储不可用时保留当前列表
    }
  }

  Future<void> _openTrash() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const TrashPage()));
    if (!mounted) return;
    await _reloadCasts();
  }

  void _toggleSelecting() {
    setState(() {
      _selecting = !_selecting;
      if (!_selecting) _selected.clear();
    });
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.dialogFace,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: MjColors.goldLine.withValues(alpha: 0.28)),
        ),
        titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 6),
        contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        title: Text(
          title,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 17,
            letterSpacing: 0.5,
            color: MjColors.textPrimary,
          ),
        ),
        content: Text(
          message,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            height: 1.7,
            color: MjColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              '取消',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                color: MjColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              backgroundColor: MjColors.error.withValues(alpha: 0.16),
              foregroundColor: MjColors.error,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MjRadius.outer),
                side: BorderSide(color: MjColors.error.withValues(alpha: 0.45)),
              ),
            ),
            child: Text(
              '确认删除',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MjColors.error,
              ),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _deleteSingleBirth(BirthInfo b) async {
    final state = AppScope.of(context);
    final ok = await _confirmDelete(
      title: '删除排盘记录',
      message: '确认要删除这条排盘记录吗？删除后将移入回收站，可在回收站恢复。',
    );
    if (!ok) return;
    await state.removeHistory(b);
    if (!mounted) return;
    setState(() => _selected.remove(_keyOfBirth(b)));
  }

  Future<void> _deleteSingleCast(CastHistoryEntry c) async {
    final scope = _scope ?? 'guest';
    final ok = await _confirmDelete(
      title: '删除起课记录',
      message: '确认要删除这条起课记录吗？删除后将移入回收站，可在回收站恢复。',
    );
    if (!ok) return;
    await HistoryStore.removeEntry(c, scope: scope);
    if (!mounted) return;
    setState(() => _selected.remove(_keyOfCast(c)));
    await _reloadCasts();
  }

  Future<void> _deleteSelected(
    List<BirthInfo> births,
    List<CastHistoryEntry> casts,
  ) async {
    final state = AppScope.of(context);
    final scope = _scope ?? 'guest';
    final pickedBirths = births
        .where((b) => _selected.contains(_keyOfBirth(b)))
        .toList();
    final pickedCasts = casts
        .where((c) => _selected.contains(_keyOfCast(c)))
        .toList();
    final n = pickedBirths.length + pickedCasts.length;
    if (n == 0) return;
    final ok = await _confirmDelete(
      title: '批量删除记录',
      message: '确认要删除所选的 $n 条排盘记录吗？删除后将移入回收站，可在回收站恢复。',
    );
    if (!ok || !mounted) return;
    if (pickedBirths.isNotEmpty) {
      await state.removeHistories(pickedBirths);
    }
    if (pickedCasts.isNotEmpty) {
      await HistoryStore.removeEntries(pickedCasts, scope: scope);
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    await _reloadCasts();
  }

  /// 记录列表为空时的提示：区分「从未排盘」「筛选无结果」「搜索无结果」。
  String _emptyRecordsHint(String q) {
    if (q.isNotEmpty) return '没有找到匹配「$_query」的记录。';
    if (_filter == 'all') return '还没有排盘记录。排一张盘就会自动记在这里。';
    return '当前筛选下没有记录。';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final births = state.history;
    final trashCount = state.historyTrash.length + _castTrashCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const MjSectionTitle(index: '03', title: '排盘记录'),
            const Spacer(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openTrash,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.delete_sweep_outlined,
                      size: 15,
                      color: MjColors.goldBright,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      trashCount > 0 ? '回收站 $trashCount' : '回收站',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s4),
        // 搜索：纸感胶囊输入框
        MjPaperCard(
          radius: MjRadius.outer,
          padding: const EdgeInsets.symmetric(
            horizontal: MjGrid.s4,
            vertical: 1,
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 16, color: MjColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    color: MjColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: '搜索名字 / 日期 / 术数',
                    hintStyle: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              ),
              if (_query.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  child: Icon(Icons.close, size: 15, color: MjColors.textMuted),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        // 出生档案 + 起课记录
        FutureBuilder<List<CastHistoryEntry>>(
          future: _castsFuture,
          builder: (context, snap) {
            final casts = snap.data ?? const <CastHistoryEntry>[];
            final q = _query.toLowerCase();
            bool birthHitsQuery(BirthInfo b) {
              if (q.isEmpty) return true;
              final text =
                  '${b.name ?? ''} ${_dateOf(b)} ${b.year}-${b.month}-${b.day} '
                          '${state.birthTag(b)} ${_kindLabel(_kindOfBirth(state, b))}'
                      .toLowerCase();
              return text.contains(q);
            }

            bool castHitsQuery(CastHistoryEntry c) {
              if (q.isEmpty) return true;
              final text =
                  '${c.title} ${c.headline} ${c.tag} '
                          '${c.input['name'] ?? ''} ${c.input['question'] ?? ''}'
                      .toLowerCase();
              return text.contains(q);
            }

            final searchedBirths = births.where(birthHitsQuery).toList();
            final searchedCasts = casts.where(castHitsQuery).toList();
            final countAll = searchedBirths.length + searchedCasts.length;
            final countZiwei = searchedBirths.where((b) {
              final k = _kindOfBirth(state, b);
              return k == 'ziwei' || k == 'heming';
            }).length;
            final countBazi = searchedBirths
                .where((b) => _kindOfBirth(state, b) == 'bazi')
                .length;
            final countVedic = searchedBirths
                .where((b) => _kindOfBirth(state, b) == 'vedic')
                .length;
            final countPinned =
                searchedBirths.where(state.isBirthPinned).length +
                searchedCasts.where((c) => c.pinned).length;
            final countOther = searchedCasts.length;

            var filteredBirths = searchedBirths
                .where((b) => _birthMatchesFilter(state, b))
                .toList();
            var filteredCasts = searchedCasts
                .where(_castMatchesFilter)
                .toList();
            filteredBirths = [
              ...filteredBirths.where(state.isBirthPinned),
              ...filteredBirths.where((b) => !state.isBirthPinned(b)),
            ];
            filteredCasts = [
              ...filteredCasts.where((c) => c.pinned),
              ...filteredCasts.where((c) => !c.pinned),
            ];
            // 清理已被删除 / 被搜索过滤掉的选择项
            final visibleKeys = <String>{
              for (final b in filteredBirths) _keyOfBirth(b),
              for (final c in filteredCasts) _keyOfCast(c),
            };
            _selected.removeWhere((k) => !visibleKeys.contains(k));

            final total = filteredBirths.length + filteredCasts.length;
            final chips = Padding(
              padding: const EdgeInsets.only(bottom: MjGrid.s3),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterCapsule(
                      label: '全部',
                      count: countAll,
                      active: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                    _FilterCapsule(
                      label: '紫微',
                      count: countZiwei,
                      active: _filter == 'ziwei',
                      onTap: () => setState(() => _filter = 'ziwei'),
                    ),
                    _FilterCapsule(
                      label: '八字',
                      count: countBazi,
                      active: _filter == 'bazi',
                      onTap: () => setState(() => _filter = 'bazi'),
                    ),
                    _FilterCapsule(
                      label: '吠陀',
                      count: countVedic,
                      active: _filter == 'vedic',
                      onTap: () => setState(() => _filter = 'vedic'),
                    ),
                    _FilterCapsule(
                      label: '仅收藏',
                      count: countPinned,
                      active: _filter == 'pinned',
                      onTap: () => setState(() => _filter = 'pinned'),
                    ),
                    _FilterCapsule(
                      label: '其他术数',
                      count: countOther,
                      active: _filter == 'other',
                      onTap: () => setState(() => _filter = 'other'),
                    ),
                  ],
                ),
              ),
            );
            if (total == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  chips,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: MjGrid.s4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          q.isEmpty && _filter == 'all'
                              ? MjUxCopy.homeEmptyRecordsTitle
                              : _emptyRecordsHint(q),
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: MjColors.textSecondary,
                          ),
                        ),
                        if (q.isEmpty && _filter == 'all') ...[
                          const SizedBox(height: MjGrid.s1),
                          Text(
                            MjUxCopy.homeEmptyRecordsBody,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              height: 1.55,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            }
            final allSelected =
                visibleKeys.isNotEmpty && visibleKeys.every(_selected.contains);
            final selectedCount = visibleKeys.where(_selected.contains).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                chips,
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s2),
                  child: Row(
                    children: [
                      Text(
                        _selecting && selectedCount > 0
                            ? '共 $total 条 · 已选 $selectedCount'
                            : '共 $total 条',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10.5,
                          letterSpacing: 1,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _toggleSelecting,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Text(
                            _selecting ? '完成' : '批量删除',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11.5,
                              color: MjColors.goldBright,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_selecting)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MjGrid.s3),
                    child: Row(
                      children: [
                        _RecordActionChip(
                          label: allSelected ? '取消全选' : '全选',
                          onTap: () => setState(() {
                            if (allSelected) {
                              _selected.removeAll(visibleKeys);
                            } else {
                              _selected.addAll(visibleKeys);
                            }
                          }),
                        ),
                        const SizedBox(width: MjGrid.s2),
                        _RecordActionChip(
                          label: selectedCount > 0
                              ? '删除所选（$selectedCount）'
                              : '删除所选',
                          destructive: true,
                          enabled: selectedCount > 0,
                          onTap: () =>
                              _deleteSelected(filteredBirths, filteredCasts),
                        ),
                      ],
                    ),
                  ),
                for (final b in filteredBirths)
                  _RecordTile(
                    icon: Icons.grid_on_rounded,
                    title: (b.name == null || b.name!.isEmpty)
                        ? '未命名 · ${b.year}-${b.month}-${b.day}'
                        : b.name!,
                    subtitle: _dateOf(b),
                    tag: _kindLabel(_kindOfBirth(state, b)),
                    groupTag: state.birthTag(b),
                    pinned: state.isBirthPinned(b),
                    selecting: _selecting,
                    selected: _selected.contains(_keyOfBirth(b)),
                    onTap: _selecting
                        ? () => setState(() {
                            final k = _keyOfBirth(b);
                            if (!_selected.remove(k)) _selected.add(k);
                          })
                        : () => widget.onOpenBirth(b),
                    onToggle: () => setState(() {
                      final k = _keyOfBirth(b);
                      if (!_selected.remove(k)) _selected.add(k);
                    }),
                    onDelete: () => _deleteSingleBirth(b),
                    onPin: () => _toggleBirthPin(b),
                    onEditTag: () => _editBirthTag(b),
                  ),
                for (final c in filteredCasts)
                  _RecordTile(
                    icon: Icons.casino_outlined,
                    title: '${c.input['name'] ?? c.headline}'.trim().isEmpty
                        ? c.title
                        : '${c.input['name'] ?? c.headline}',
                    subtitle:
                        '${c.title} · ${DateTime.fromMillisecondsSinceEpoch(c.at).toString().substring(0, 16)}',
                    tag: '起课',
                    groupTag: c.tag,
                    pinned: c.pinned,
                    selecting: _selecting,
                    selected: _selected.contains(_keyOfCast(c)),
                    onTap: _selecting
                        ? () => setState(() {
                            final k = _keyOfCast(c);
                            if (!_selected.remove(k)) _selected.add(k);
                          })
                        : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => buildMethodPage(c.method),
                            ),
                          ),
                    onToggle: () => setState(() {
                      final k = _keyOfCast(c);
                      if (!_selected.remove(k)) _selected.add(k);
                    }),
                    onDelete: () => _deleteSingleCast(c),
                    onPin: () => _toggleCastPin(c),
                    onEditTag: () => _editCastTag(c),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FilterCapsule extends StatelessWidget {
  const _FilterCapsule({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            color: active
                ? MjColors.goldBright.withValues(alpha: 0.16)
                : MjColors.goldBright.withValues(alpha: 0.04),
            border: Border.all(
              color: active
                  ? MjColors.goldBright
                  : MjColors.goldLine.withValues(alpha: 0.28),
            ),
          ),
          child: Text(
            '$label $count',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? MjColors.goldBright : MjColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 排盘记录里的小胶囊操作按钮（全选 / 删除所选）。
class _RecordActionChip extends StatelessWidget {
  const _RecordActionChip({
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? MjColors.textMuted.withValues(alpha: 0.5)
        : (destructive ? MjColors.error : MjColors.goldBright);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(color: color.withValues(alpha: 0.45)),
          color: destructive && enabled
              ? MjColors.error.withValues(alpha: 0.10)
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tag,
    required this.onTap,
    required this.onDelete,
    this.onToggle,
    this.onPin,
    this.onEditTag,
    this.groupTag = '',
    this.pinned = false,
    this.selecting = false,
    this.selected = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String tag;
  final String groupTag;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onToggle;
  final VoidCallback? onPin;
  final VoidCallback? onEditTag;
  final bool selecting;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s2),
      child: MjPaperCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: MjColors.goldLine),
            const SizedBox(width: MjGrid.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13.5,
                            color: MjColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 9,
                            color: MjColors.goldLine,
                          ),
                        ),
                      ),
                      if (groupTag.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: selecting ? null : onEditTag,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                MjRadius.pill,
                              ),
                              color: MjColors.goldBright.withValues(
                                alpha: 0.10,
                              ),
                              border: Border.all(
                                color: MjColors.goldLine.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              groupTag,
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 9,
                                color: MjColors.goldBright,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (selecting)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onToggle ?? onTap,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: selected ? MjColors.goldBright : MjColors.textMuted,
                  ),
                ),
              )
            else ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onPin,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    pinned ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 18,
                    color: pinned ? MjColors.goldBright : MjColors.textMuted,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onEditTag,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.sell_outlined,
                    size: 16,
                    color: groupTag.isEmpty
                        ? MjColors.textMuted
                        : MjColors.goldBright,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDelete,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 页脚：产地与版本，弱化但不消失。
class _CraftNote extends StatelessWidget {
  const _CraftNote();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        '本地引擎 · 可复核 · 可追溯',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 10,
          letterSpacing: 1.6,
          color: MjColors.textMuted,
        ),
      ),
    );
  }
}


/// 主页「排盘记录」下方：AI 解读历史快捷入口（显示最近一次解读摘要）。
class _HomeAiHistoryEntry extends StatefulWidget {
  const _HomeAiHistoryEntry();

  @override
  State<_HomeAiHistoryEntry> createState() => _HomeAiHistoryEntryState();
}

class _HomeAiHistoryEntryState extends State<_HomeAiHistoryEntry> {
  List<AiHistoryEntry> _items = const [];
  String _scope = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.maybeOf(context)?.user?.id ?? 'guest';
    if (scope != _scope) {
      _scope = scope;
      _load();
    }
  }

  Future<void> _load() async {
    final items = await AiHistoryStore.load(scope: _scope);
    if (!mounted) return;
    setState(() => _items = items);
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AiHistoryPage()),
    );
    if (mounted) await _load();
  }

  static String _ago(int ms) {
    if (ms <= 0) return '';
    final diff = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(ms),
    );
    if (diff.isNegative || diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.month)}-${two(d.day)}';
  }

  String get _subtitle {
    if (_items.isEmpty) {
      return L10n.t(
        '回看之前生成的解读全文，支持单条删除',
        'Review past AI readings and delete single entries',
      );
    }
    var latest = _items.first;
    for (final e in _items) {
      if (e.at > latest.at) latest = e;
    }
    final person = (latest.person ?? '').trim().isEmpty
        ? '未命名'
        : latest.person!.trim();
    final title = latest.title.trim().isEmpty ? latest.method : latest.title.trim();
    return L10n.t(
      '最近：$person · $title · ${_ago(latest.at)} · 共 ${_items.length} 条',
      'Latest: $person · $title · ${_ago(latest.at)} · ${_items.length} entries',
    );
  }

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      key: const ValueKey('home-ai-history-entry'),
      radius: MjRadius.outer,
      padding: EdgeInsets.zero,
      onTap: _open,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MjGrid.s4, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: MjColors.goldLine.withValues(alpha: 0.12),
                border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.3)),
              ),
              child: Icon(Icons.history_rounded, size: 18, color: MjColors.goldBright),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L10n.t('AI 解读历史', 'AI Reading History'),
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 19, color: MjColors.goldLine),
          ],
        ),
      ),
    );
  }
}
