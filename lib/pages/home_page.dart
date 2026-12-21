/// 主页。
///
/// 2026-12-17 改版（v1.7.5）：
/// - 删除「三盘与全部术数」按钮；
/// - 01 三盘立命（三行索引，不是圆盘）；
/// - 02 模型介绍（七档速览，点开完整模型介绍页）；
/// - 03 排盘记录：显示全部排盘记录（含起课记录），支持按名字搜索、单条删除；
/// - 禁止：大圆盘、星空、重复入口、文字被挡。
library;

import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/model_tiers.dart';
import '../design/tokens.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/surface.dart';
import 'model_intro_page.dart';
import 'trash_page.dart';
import 'methods/method_pages.dart';

class HomePage extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return MjAmbientBackdrop(
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(
            MjGrid.s4,
            MjGrid.s5,
            MjGrid.s4,
            MediaQuery.of(context).viewPadding.bottom + 136,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Hero(),
              const SizedBox(height: MjGrid.s5),
              MjPillButton(
                label: '开始排盘',
                icon: Icons.auto_awesome_outlined,
                expand: true,
                onPressed: onStartChart,
              ),
              const SizedBox(height: MjGrid.s10),
              // 01 三盘立命：三行索引
              const MjSectionTitle(index: '01', title: '三盘立命'),
              const SizedBox(height: MjGrid.s4),
              _ThreePans(onOpen: onOpenMainChart, onOpenRoute: onOpenRoute),
              const SizedBox(height: MjGrid.s8),
              // 02 模型介绍
              const MjSectionTitle(index: '02', title: '模型介绍'),
              const SizedBox(height: MjGrid.s4),
              const _ModelIntro(),
              const SizedBox(height: MjGrid.s8),
              // 03 排盘记录
              _RecordsSection(onOpenBirth: (b) => onOpenLastChart?.call(b)),
              const SizedBox(height: MjGrid.s10),
              const _CraftNote(),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// 首屏英雄卡：一块悬浮液态玻璃，背后透出棱镜柔光，文案保持克制。
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: ShapeBorderClipper(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(32),
        ),
        textDirection: TextDirection.ltr,
      ),
      child: MjGlassPanel(
        radius: 32,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
        tinted: true,
        tint: MjColors.liquidGold,
        child: Stack(
          children: [
            // 液态光球：右上角斜射入玻璃的棱镜光斑
            Positioned(
              right: -54,
              top: -76,
              child: IgnorePointer(
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.15, 0.2),
                      colors: MjColors.isLight
                          ? const [
                              Color(0xCCFFFFFF),
                              Color(0x66E4E5E6),
                              Color(0x26D8D9DA),
                              Color(0x00FFFFFF),
                            ]
                          : const [
                              Color(0x55FFF5E0),
                              Color(0x33E7C685),
                              Color(0x1FB06A4A),
                              Color(0x005C927A),
                            ],
                      stops: const [0.0, 0.32, 0.66, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 120,
              bottom: -78,
              child: IgnorePointer(
                child: Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: MjColors.isLight
                          ? const [
                              Color(0x33D9DADB),
                              Color(0x14E7E8E9),
                              Color(0x00FFFFFF),
                            ]
                          : const [
                              Color(0x2A5C927A),
                              Color(0x0FB97A88),
                              Color(0x00FFFFFF),
                            ],
                      stops: const [0.0, 0.52, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '墨荆',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 36,
                        height: 1.08,
                        color: MjColors.textPrimary,
                        letterSpacing: 2.5,
                        shadows: [
                          Shadow(
                            color: MjColors.isLight
                                ? const Color(0x12000000)
                                : MjColors.goldBright.withAlpha(0x66),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: MjGrid.s3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        gradient: LinearGradient(
                          colors: MjColors.isLight
                              ? const [Color(0xE6FFFFFF), Color(0xCCEFEFF0)]
                              : const [Color(0x33FFF5E0), Color(0x14E4C47F)],
                        ),
                        border: Border.all(
                          color: MjColors.isLight
                              ? const Color(0x336A7279)
                              : const Color(0x66FFF1D9),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        MjColors.isLight ? '淡灰 · 原生术数引擎' : '墨金 · 原生术数引擎',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 9.5,
                          letterSpacing: 0.8,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MjGrid.s3),
                Text(
                  '以历法为骨，以星曜为血。\n'
                  '三盘立命，一以贯之。',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16.5,
                    height: 1.78,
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
                    fontSize: 12,
                    height: 1.75,
                    color: MjColors.textSecondary,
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

/// 立命入口：**00 紫微斗数** + **01 其他（点开）**。
class _ThreePans extends StatefulWidget {
  const _ThreePans({required this.onOpen, required this.onOpenRoute});

  final ValueChanged<String> onOpen;
  final ValueChanged<String> onOpenRoute;

  @override
  State<_ThreePans> createState() => _ThreePansState();
}

class _ThreePansState extends State<_ThreePans> {
  bool _othersOpen = false;

  static _PanItem get _ziwei => _PanItem(
    kind: 'ziwei',
    ordinal: '00',
    name: '紫微斗数',
    latin: 'ZIWEI DOUSHU',
    brief: '十二宫垣、十四主星，以命身二宫定格局',
    accent: MjColors.goldBright,
  );

  /// 其余命类（东玄 / 西玄），按目录顺序
  List<MjSystemEntry> get _others => [
    for (final e in kSystems)
      if (e.pillar == MjPillar.ming && e.id != 'east-ming-ziwei') e,
  ];

  @override
  Widget build(BuildContext context) {
    final others = _others;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PanRow(item: _ziwei, onTap: () => widget.onOpen(_ziwei.kind)),
        const SizedBox(height: MjGrid.s3),
        _PanRow(
          item: _PanItem(
            kind: 'others',
            ordinal: '01',
            name: _othersOpen ? '其他 · 收起' : '其他 · ${others.length} 门',
            latin: 'ALL NATAL SYSTEMS',
            brief: '东玄与西玄的全部命类，点开选择',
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
                  '一炉七档，各司其长',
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
            '「✦ 智能」自动换源、优先调度最稳的一条线；也可按需点名模型，'
            '换一种笔法看同一张盘。档位只说明适合什么，不改思考强度。',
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
              for (final t in kModelTiers)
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

/// 04 排盘记录：全部排盘记录（出生档案 + 起课记录），可搜索名字，可单条删除。
class _RecordsSection extends StatefulWidget {
  const _RecordsSection({required this.onOpenBirth});

  final ValueChanged<BirthInfo> onOpenBirth;

  @override
  State<_RecordsSection> createState() => _RecordsSectionState();
}

class _RecordsSectionState extends State<_RecordsSection> {
  final _search = TextEditingController();
  String _query = '';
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
      if (_selecting) {
        _selected.clear();
        _selecting = false;
      } else {
        _selecting = true;
      }
    });
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.isLight
            ? const Color(0xFFFFFBF2)
            : const Color(0xFF1C150E),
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
        // 搜索：液态玻璃胶囊输入框
        MjGlassPanel(
          radius: 24,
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
            final filteredBirths = births.where((b) {
              if (q.isEmpty) return true;
              final text =
                  '${b.name ?? ''} ${_dateOf(b)} ${b.year}-${b.month}-${b.day}'
                      .toLowerCase();
              return text.contains(q);
            }).toList();
            final filteredCasts = casts.where((c) {
              if (q.isEmpty) return true;
              final text =
                  '${c.title} ${c.headline} '
                          '${c.input['name'] ?? ''} ${c.input['question'] ?? ''}'
                      .toLowerCase();
              return text.contains(q);
            }).toList();
            // 清理已被删除 / 被搜索过滤掉的选择项
            final visibleKeys = <String>{
              for (final b in filteredBirths) _keyOfBirth(b),
              for (final c in filteredCasts) _keyOfCast(c),
            };
            _selected.removeWhere((k) => !visibleKeys.contains(k));

            final total = filteredBirths.length + filteredCasts.length;
            if (total == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: MjGrid.s4),
                child: Text(
                  q.isEmpty ? '还没有排盘记录。排一张盘就会自动记在这里。' : '没有找到匹配「$_query」的记录。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    color: MjColors.textMuted,
                  ),
                ),
              );
            }
            final allSelected =
                visibleKeys.isNotEmpty && visibleKeys.every(_selected.contains);
            final selectedCount = visibleKeys.where(_selected.contains).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                    tag: '命盘',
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
                  ),
              ],
            );
          },
        ),
      ],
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
    this.selecting = false,
    this.selected = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String tag;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onToggle;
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
            else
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
