/// 知识库 · 术数总库 —— 对齐网页端 `/knowledge`。
///
/// 这是知识库的唯一总入口：
///   01 全部术数体系（东玄/西玄 × 命/相/卜，66 门，含开发中与资料收集状态）
///   02 文献资料（古籍原典 3 部 + 五套专题资料）
///   03 紫微专题（14 主星 × 13 宫位 = 182 页）
///
/// 目录只展示真实存在的资料入口；未完成的体系保留登记与状态，不伪造内容。
library;

import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/classics.dart';
import '../data/knowledge.dart';
import '../design/tokens.dart';
import '../remote/knowledge_api.dart' show DatasetMeta, kDatasetSets;
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'bazi_page.dart';
import 'buqua_page.dart';
import 'chart_page.dart';
import 'dataset_page.dart';
import 'heming_page.dart';
import 'knowledge_star_page.dart';
import 'library_page.dart';
import 'vedic_page.dart';
import 'methods/method_pages.dart';

/// 哪些体系已有资料入口（与网页端 catalog 的 `knowledge` 字段一致）。
const Map<String, String> _knowledgeRoute = {
  'east-ming-ziwei': 'ziwei',
  'east-ming-bazi': 'bazi',
  'east-ming-huangji': 'huangji',
  'east-xiang-mianxiang': 'face',
  'east-xiang-shouxiang': 'face',
  'east-bu-meihua': 'meihua',
  'west-bu-tarot': 'tarot',
};

/// 六个分组（顺序与网页端 GROUPS 一致）。
const List<_Group> _groups = [
  _Group(MjTradition.east, MjPillar.ming, '东玄 · 命', 'EAST / NATAL', '以出生时间与命定参数推一生'),
  _Group(MjTradition.east, MjPillar.xiang, '东玄 · 相', 'EAST / FORM', '观形貌、观环境，以象断吉凶'),
  _Group(MjTradition.east, MjPillar.bu, '东玄 · 卜', 'EAST / DIVINATION', '因事起占，问一时之机'),
  _Group(MjTradition.west, MjPillar.ming, '西玄 · 命', 'WEST / NATAL', '本命盘、类型学与灵魂路径'),
  _Group(MjTradition.west, MjPillar.xiang, '西玄 · 相', 'WEST / FORM', '掌型、颅相、符号与天象征象'),
  _Group(MjTradition.west, MjPillar.bu, '西玄 · 卜', 'WEST / DIVINATION', '牌卡、符文、骰子与择时占'),
];

class _Group {
  const _Group(this.tradition, this.pillar, this.label, this.en, this.note);
  final MjTradition tradition;
  final MjPillar pillar;
  final String label;
  final String en;
  final String note;
}

class KnowledgePage extends StatefulWidget {
  const KnowledgePage({super.key, this.onOpenShushu});

  /// 兼容旧调用：资料卡上的「去排盘」回调。留空时页面自行跳转。
  final void Function(String id)? onOpenShushu;

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class _KnowledgePageState extends State<KnowledgePage> {
  final GlobalKey _systemsKey = GlobalKey();
  final GlobalKey _materialsKey = GlobalKey();
  final GlobalKey _starsKey = GlobalKey();
  late Future<List<MjBook>> _booksFuture;

  /// 术数总目的选取方式：与「术数」目录一致——先选传统，再选命/相/卜
  MjTradition? _tradition;
  MjPillar? _pillar;

  /// 右侧索引导航是否展开
  bool _indexOpen = false;

  @override
  void initState() {
    super.initState();
    _booksFuture = MjClassics.instance.load();
  }

  int get _liveCount =>
      kSystems.where((e) => e.status == MjSystemStatus.live).length;

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      alignment: 0.04,
    );
  }

  /// 与目录页同一套分派：专属页 → 主盘页 → 工作台。
  void _enterSystem(MjSystemEntry e) {
    final knowledge = _knowledgeRoute[e.id];
    if (knowledge != null) {
      if (knowledge == 'ziwei') {
        _push(KnowledgeStarPage(star: '紫微', topicKey: 'overview'));
      } else {
        _push(DatasetPage(initialId: knowledge, onOpenRoute: _enterRoute));
      }
      return;
    }
    final route = e.route;
    if (route == null) return;
    final note = trialNoteOf(e);
    if (note == null) {
      _enterRoute(route);
      return;
    }
    // 试运行条目：进工作台并把口径说明顶在页首（与目录页同策略）
    final id = kRouteToWorkbenchId[route];
    if (id == null) return;
    _push(buildMethodPage(id, trial: note));
  }

  /// 网页端路由字符串 → 本机页面。
  void _enterRoute(String route) {
    switch (route) {
      case '/chart':
        _push(const ChartPage());
      case '/bazi':
        _push(const BaziPage());
      case '/vedic':
        _push(const VedicPage());
      case '/heming':
        _push(const HemingPage());
      case '/buqua':
        _push(const BuquaPage());
      default:
        final id = kRouteToWorkbenchId[route];
        if (id != null) {
          if (widget.onOpenShushu != null) {
            widget.onOpenShushu!(id);
          } else {
            _push(buildMethodPage(id));
          }
        }
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MjBook>>(
      future: _booksFuture,
      builder: (context, snap) {
        final books = snap.data ?? const <MjBook>[];
        final bookCount = books.isEmpty ? 3 : books.length;
        final materialCount = kDatasetSets.length + bookCount;

        return Stack(
          children: [
            MjPageShell(
              title: '知识库',
              subtitle: '术数总库 · 东玄西玄全部术数与资料',
              actions: [
                TextButton(
                  onPressed: () => setState(() => _indexOpen = !_indexOpen),
                  child: Text(
                    '索引',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.caption,
                      color: MjColors.goldLine,
                    ),
                  ),
                ),
              ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Hero(systemCount: kSystems.length),
              const SizedBox(height: MjGrid.s2),
              _Stats(
                systems: kSystems.length,
                live: _liveCount,
                materials: materialCount,
                topics: kTopicCount,
              ),
              const SizedBox(height: MjGrid.s3),
              _JumpBar(
                systems: kSystems.length,
                materials: materialCount,
                topics: kTopicCount,
                books: bookCount,
                onSystems: () => _scrollTo(_systemsKey),
                onMaterials: () => _scrollTo(_materialsKey),
                onTopics: () => _scrollTo(_starsKey),
                onBooks: () => _push(const LibraryPage()),
              ),

              // ── 01 术数总目 ─────────────────────────────────────────
              Container(key: _systemsKey, margin: const EdgeInsets.only(top: 40)),
              const _SectionHead(
                kicker: '01 / ALL SYSTEMS',
                title: '术数总目',
                note: '六门分类，全部登记；选取方式与「术数」目录一致。',
              ),
              _FilterBar(
                tradition: _tradition,
                pillar: _pillar,
                onTradition: (t) => setState(() => _tradition = t),
                onPillar: (p) => setState(() => _pillar = p),
              ),
              for (final group in _groups.where((g) =>
                  (_tradition == null || g.tradition == _tradition) &&
                  (_pillar == null || g.pillar == _pillar)))
                _GroupBlock(
                  group: group,
                  entries: kSystems
                      .where((e) =>
                          e.tradition == group.tradition &&
                          e.pillar == group.pillar)
                      .toList(),
                  knowledgeOf: (e) => _knowledgeRoute.containsKey(e.id),
                  onTap: _enterSystem,
                ),

              // ── 02 文献与资料 ───────────────────────────────────────
              Container(key: _materialsKey, margin: const EdgeInsets.only(top: 40)),
              const _SectionHead(
                kicker: '02 / ALL MATERIALS',
                title: '文献与资料',
                note: '古籍原典与专题资料，皆可从这里进入正文。',
              ),
              const SizedBox(height: MjGrid.s3),
              _LibraryCard(
                bookCount: bookCount,
                paragraphCount:
                    books.isEmpty ? 75 : books.fold(0, (s, b) => s + b.paragraphCount),
                onTap: () => _push(const LibraryPage()),
              ),
              const SizedBox(height: MjGrid.s3),
              for (final set in kDatasetSets)
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s3),
                  child: _DatasetCard(
                    meta: set,
                    onTap: () => _push(DatasetPage(
                      initialId: set.id,
                      onOpenRoute: _enterRoute,
                    )),
                    onGo: set.route == null
                        ? null
                        : () => _enterRoute(set.route!),
                  ),
                ),
              const SizedBox(height: MjGrid.s1),
              for (var i = 0; i < books.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s2),
                  child: _BookRow(
                    index: i + 1,
                    book: books[i],
                    onTap: () => _push(
                      LibraryBookPage(bookSlug: books[i].slug),
                    ),
                  ),
                ),

              // ── 03 紫微专题 ─────────────────────────────────────────
              Container(key: _starsKey, margin: const EdgeInsets.only(top: 40)),
              const _SectionHead(
                kicker: '03 / ZIWEI · 182 TOPICS',
                title: '紫微专题',
                note: '十四主星 × 十三宫位，一星一页、按宫查义；每页附古籍原文对照。',
              ),
              const SizedBox(height: MjGrid.s3),
              for (final star in kAllStars)
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s3),
                  child: _StarCard(
                    star: star,
                    onTopic: (topic) => _push(KnowledgeStarPage(
                      star: star,
                      topicKey: topic.key,
                    )),
                  ),
                ),

              const SizedBox(height: MjGrid.s6),
              Container(
                padding: const EdgeInsets.only(top: MjGrid.s4),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: MjColors.goldLine.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '墨荆 · 术数总库',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 9,
                        letterSpacing: 2,
                        color: MjColors.goldLine,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '所有内容仅供传统文化研究与娱乐参考，不构成医疗、法律、投资或人生决策建议。',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 9.5,
                        height: 1.7,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MjGrid.s8),
            ],
          ),
            ),
            if (_indexOpen) _indexPanel(books),
          ],
        );
      },
    );
  }

  /// 右侧索引导航：点开后从右侧滑入，内容就是本页全部资料的索引。
  void _closeIndex() => setState(() => _indexOpen = false);

  Widget _indexPanel(List<MjBook> books) {
    final w = MediaQuery.sizeOf(context).width;
    final palaces = <String>{for (final t in kTopics) t.palace}.toList();
    return Stack(
      children: [
        GestureDetector(
          onTap: _closeIndex,
          child: Container(color: MjColors.isLight ? const Color(0x591B1F24) : Colors.black.withValues(alpha: 0.55)),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 1, end: 0),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => Transform.translate(
              offset: Offset(v * w * 0.82, 0),
              child: child,
            ),
            child: Container(
              width: w * 0.82,
              height: double.infinity,
              decoration: BoxDecoration(
                color: MjColors.inkRaised,
                border: Border(left: BorderSide(color: MjColors.goldLine.withAlpha(0x33))),
              ),
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        MjGrid.s5,
                        MjGrid.s4,
                        MjGrid.s2,
                        MjGrid.s3,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '知识库索引',
                              style: TextStyle(
                                fontFamily: MjFont.serif,
                                fontSize: 20,
                                letterSpacing: 1,
                                color: MjColors.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _closeIndex,
                            icon: Icon(
                              Icons.close,
                              size: 22,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const MjHairLine(opacity: 0.12),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          MjGrid.s5,
                          MjGrid.s3,
                          MjGrid.s5,
                          MjGrid.s8,
                        ),
                        children: [
                          _IndexGroup('术数总目 · ${kSystems.length} 门'),
                          for (final g in _groups)
                            _IndexRow(
                              label: g.label,
                              note: '${kSystems.where((e) => e.tradition == g.tradition && e.pillar == g.pillar).length} 门',
                              onTap: () {
                                _closeIndex();
                                _scrollTo(_systemsKey);
                              },
                            ),
                          _IndexGroup('文献与资料'),
                          _IndexRow(
                            label: '古籍原典',
                            note: '${books.length} 部',
                            onTap: () {
                              _closeIndex();
                              _push(const LibraryPage());
                            },
                          ),
                          for (final set in kDatasetSets)
                            _IndexRow(
                              label: set.name,
                              note: '专题资料',
                              onTap: () {
                                _closeIndex();
                                _push(DatasetPage(
                                  initialId: set.id,
                                  onOpenRoute: _enterRoute,
                                ));
                              },
                            ),
                          _IndexGroup('紫微专题 · $kTopicCount 页'),
                          for (final star in kAllStars)
                            _IndexRow(
                              label: star,
                              note: '主星',
                              onTap: () {
                                _closeIndex();
                                _push(KnowledgeStarPage(
                                  star: star,
                                  topicKey: 'overview',
                                ));
                              },
                            ),
                          _IndexGroup('十三宫位'),
                          for (final palace in palaces)
                            _IndexRow(
                              label: '$palace宫',
                              note: '按宫查义',
                              onTap: () {
                                _closeIndex();
                                _scrollTo(_starsKey);
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 索引分组标题
class _IndexGroup extends StatelessWidget {
  const _IndexGroup(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s4, bottom: MjGrid.s2),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.tiny,
          letterSpacing: 1.5,
          color: MjColors.textMuted,
        ),
      ),
    );
  }
}

/// 索引里的一行
class _IndexRow extends StatelessWidget {
  const _IndexRow({
    required this.label,
    required this.note,
    required this.onTap,
  });

  final String label;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  color: MjColors.textPrimary,
                ),
              ),
            ),
            Text(
              note,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: MjColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Hero
// ===========================================================================

class _Hero extends StatelessWidget {
  const _Hero({required this.systemCount});

  final int systemCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        MjGrid.s5,
        MjGrid.s5,
        MjGrid.s5,
        MjGrid.s4,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: MjColors.isLight
              ? const [
                  Color(0xFFFFFFFF),
                  Color(0xFFF7F9F9),
                  Color(0xFFECEFF0),
                ]
              : [
                  const Color(0xFF2B1E0E),
                  MjColors.inkCard,
                  const Color(0xFF140D06),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.55, 1],
        ),
        borderRadius: BorderRadius.circular(MjRadius.outer),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MOJING INDEX · 知识库',
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: 9,
              letterSpacing: 2.6,
              color: MjColors.goldLine,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: '术数总库'),
                TextSpan(
                  text: '。',
                  style: TextStyle(
                    color: MjColors.goldBright.withValues(alpha: 0.95),
                  ),
                ),
              ],
            ),
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 46,
              height: 1.02,
              letterSpacing: 2,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            '不只是一座紫微资料库。东玄与西玄、命相卜六门，全部在此编目；'
            '有资料的直接入卷，未完成的标明状态。先看总目，再入专题。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.9,
              letterSpacing: 0.3,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          Container(
            padding: const EdgeInsets.only(top: MjGrid.s3),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: MjColors.goldLine.withValues(alpha: 0.2),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const _MetaKey('ALL SYSTEMS'),
                    const SizedBox(width: MjGrid.s4),
                    Expanded(
                      child: Text(
                        '六门 · 全部术数',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                    Text(
                      '$systemCount',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 11,
                        color: MjColors.goldLine,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const _MetaKey('ALL MATERIALS'),
                    const SizedBox(width: MjGrid.s4),
                    Expanded(
                      child: Text(
                        '古籍 · 专题 · 182 页',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                          color: MjColors.goldBright,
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

class _MetaKey extends StatelessWidget {
  const _MetaKey(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 88,
        child: Text(
          text,
          style: TextStyle(
            fontFamily: MjFont.mono,
            fontSize: 8,
            letterSpacing: 1.6,
            color: MjColors.textMuted,
          ),
        ),
      );
}

// ===========================================================================
// 统计 / 跳转
// ===========================================================================

class _Stats extends StatelessWidget {
  const _Stats({
    required this.systems,
    required this.live,
    required this.materials,
    required this.topics,
  });

  final int systems;
  final int live;
  final int materials;
  final int topics;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MjColors.inkCard.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _Stat('$systems', '术数体系', '全部登记')),
              _vline(),
              Expanded(child: _Stat('$live', '可直接排盘', '已接引擎')),
            ],
          ),
          Container(height: 1, color: MjColors.goldLine.withValues(alpha: 0.14)),
          Row(
            children: [
              Expanded(child: _Stat('$materials', '套文献资料', '古籍与专题')),
              _vline(),
              Expanded(child: _Stat('$topics', '紫微专题', '14 主星 × 13 宫')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vline() => Container(
        width: 1,
        height: 62,
        color: MjColors.goldLine.withValues(alpha: 0.14),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.note);

  final String value;
  final String label;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s3,
        vertical: MjGrid.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 26,
              height: 1.1,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              letterSpacing: 0.6,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            note,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 9,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _JumpBar extends StatelessWidget {
  const _JumpBar({
    required this.systems,
    required this.materials,
    required this.topics,
    required this.books,
    required this.onSystems,
    required this.onMaterials,
    required this.onTopics,
    required this.onBooks,
  });

  final int systems;
  final int materials;
  final int topics;
  final int books;
  final VoidCallback onSystems;
  final VoidCallback onMaterials;
  final VoidCallback onTopics;
  final VoidCallback onBooks;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _JumpPill(label: '术数总目', count: systems, onTap: onSystems),
        _JumpPill(label: '文献资料', count: materials, onTap: onMaterials),
        _JumpPill(label: '紫微专题', count: topics, onTap: onTopics),
        _JumpPill(label: '古籍原典', count: books, onTap: onBooks, outward: true),
      ],
    );
  }
}

class _JumpPill extends StatelessWidget {
  const _JumpPill({
    required this.label,
    required this.count,
    required this.onTap,
    this.outward = false,
  });

  final String label;
  final int count;
  final VoidCallback onTap;
  final bool outward;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: MjColors.goldLine.withValues(alpha: 0.055),
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.24)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: outward ? MjColors.goldBright : MjColors.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              outward ? '$count ↗' : '$count',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 10,
                color: MjColors.goldBright,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 分组与体系卡
// ===========================================================================

class _GroupBlock extends StatelessWidget {
  const _GroupBlock({
    required this.group,
    required this.entries,
    required this.knowledgeOf,
    required this.onTap,
  });

  final _Group group;
  final List<MjSystemEntry> entries;
  final bool Function(MjSystemEntry) knowledgeOf;
  final ValueChanged<MjSystemEntry> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 14,
                height: 2,
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      MjColors.goldBright,
                      MjColors.goldBright.withValues(alpha: 0.1),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Text(
                group.label,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 19,
                  letterSpacing: 1.6,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    group.en,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 8,
                      letterSpacing: 1.4,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${entries.length}'.padLeft(2, '0'),
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 18,
                        color: MjColors.goldLine,
                      ),
                    ),
                    TextSpan(
                      text: '门',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 9,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(left: 23),
            child: Text(
              group.note,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10,
                color: MjColors.textMuted,
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _SystemCard(
                entry: e,
                hasKnowledge: knowledgeOf(e),
                onTap: () => onTap(e),
              ),
            ),
        ],
      ),
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard({
    required this.entry,
    required this.hasKnowledge,
    required this.onTap,
  });

  final MjSystemEntry entry;
  final bool hasKnowledge;
  final VoidCallback onTap;

  bool get _enterable => hasKnowledge || entry.route != null;

  String get _side {
    if (hasKnowledge) return '资料';
    if (entry.route == null) return '—';
    return entry.status == MjSystemStatus.live ? '排盘' : '试运行';
  }

  @override
  Widget build(BuildContext context) {
    final body = Container(
      padding: const EdgeInsets.all(MjGrid.s3),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            MjColors.inkRaised.withValues(alpha: 0.68),
            MjColors.inkCard.withValues(alpha: 0.72),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: MjColors.goldLine.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.28),
              ),
            ),
            child: Text(
              entry.name.characters.first,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(width: MjGrid.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                          color: MjColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (hasKnowledge)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: MjColors.goldLine.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.26),
                          ),
                        ),
                        child: Text(
                          '有资料',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 8,
                            color: MjColors.goldBright,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  entry.group,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 9,
                    letterSpacing: 0.4,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  entry.desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    height: 1.65,
                    color: MjColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(
                      alpha: entry.status == MjSystemStatus.live ? 0.44 : 0.18,
                    ),
                  ),
                  color: entry.status == MjSystemStatus.live
                      ? MjColors.goldLine.withValues(alpha: 0.09)
                      : null,
                ),
                child: Text(
                  statusLabel(entry.status),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 8,
                    color: entry.status == MjSystemStatus.live
                        ? MjColors.goldBright
                        : MjColors.textMuted,
                  ),
                ),
              ),
              if (_side != '—') ...[
                const SizedBox(height: 6),
                Text(
                  '$_side →',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 8.5,
                    color: MjColors.goldLine,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    if (!_enterable) {
      return Opacity(opacity: 0.6, child: body);
    }
    return GestureDetector(onTap: onTap, child: body);
  }
}

// ===========================================================================
// 文献与资料
// ===========================================================================

class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.kicker,
    required this.title,
    required this.note,
  });

  final String kicker;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s5, bottom: MjGrid.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kicker,
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: 9,
              letterSpacing: 2.4,
              color: MjColors.goldLine,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 32,
              height: 1.1,
              letterSpacing: 2,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            note,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              height: 1.8,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          const MjHairLine(opacity: 0.24),
        ],
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    required this.bookCount,
    required this.paragraphCount,
    required this.onTap,
  });

  final int bookCount;
  final int paragraphCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(MjGrid.s4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              MjColors.inkRaised.withValues(alpha: 0.74),
              MjColors.inkCard.withValues(alpha: 0.76),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.24)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 58,
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: MjColors.goldLine.withValues(alpha: 0.08),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.42),
                ),
              ),
              child: Text(
                '藏',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 28,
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
                    'CLASSICS / 古籍原典',
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 8.5,
                      letterSpacing: 1.6,
                      color: MjColors.goldLine,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '古籍原典库',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 23,
                      letterSpacing: 1.2,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '紫微斗数全集 · 全书 · 骨髓赋，全文检索与分段对照。',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      height: 1.7,
                      color: MjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s2),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      _Pill('$bookCount 部'),
                      _Pill('$paragraphCount 段精华'),
                      const _Pill('全文搜索'),
                    ],
                  ),
                  const SizedBox(height: MjGrid.s2),
                  Text(
                    '进入古籍库 →',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      letterSpacing: 0.8,
                      color: MjColors.goldBright,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 9,
            color: MjColors.goldLine,
          ),
        ),
      );
}

class _DatasetCard extends StatelessWidget {
  const _DatasetCard({
    required this.meta,
    required this.onTap,
    this.onGo,
  });

  final DatasetMeta meta;
  final VoidCallback onTap;
  final VoidCallback? onGo;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(MjGrid.s4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              MjColors.inkRaised.withValues(alpha: 0.70),
              MjColors.inkCard.withValues(alpha: 0.74),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: MjColors.goldLine.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    meta.icon ?? '书',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      color: MjColors.goldBright,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  meta.en,
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 7,
                    letterSpacing: 1.2,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: MjGrid.s2),
            Text(
              meta.name,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
                color: MjColors.textPrimary,
              ),
            ),
            if (meta.source != null) ...[
              const SizedBox(height: 3),
              Text(
                meta.source!,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 9.5,
                  height: 1.5,
                  color: MjColors.textMuted,
                ),
              ),
            ],
            if (meta.desc != null) ...[
              const SizedBox(height: MjGrid.s2),
              Text(
                meta.desc!,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  height: 1.7,
                  color: MjColors.textSecondary,
                ),
              ),
            ],
            if (meta.tags.isNotEmpty) ...[
              const SizedBox(height: MjGrid.s2),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final t in meta.tags) _Pill(t),
                ],
              ),
            ],
            const SizedBox(height: MjGrid.s2),
            Row(
              children: [
                Text(
                  '进入资料 →',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    letterSpacing: 0.8,
                    color: MjColors.goldBright,
                  ),
                ),
                const Spacer(),
                if (onGo != null && meta.routeLabel != null)
                  GestureDetector(
                    onTap: onGo,
                    child: Text(
                      '${meta.routeLabel} →',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10.5,
                        color: MjColors.goldLine,
                      ),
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

class _BookRow extends StatelessWidget {
  const _BookRow({
    required this.index,
    required this.book,
    required this.onTap,
  });

  final int index;
  final MjBook book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s3,
        ),
        decoration: BoxDecoration(
          color: MjColors.inkRaised.withValues(alpha: 0.44),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.18)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$index'.padLeft(2, '0'),
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 9,
                  color: MjColors.goldLine,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '《${book.title}》',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 14,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${book.dynasty} · ${book.author}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 9,
                      color: MjColors.textMuted,
                    ),
                  ),
                  Text(
                    '${book.chapters.length} 章 · ${book.paragraphCount} 段',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 9,
                      color: MjColors.goldLine,
                    ),
                  ),
                ],
              ),
            ),
            Text('→', style: TextStyle(color: MjColors.goldLine)),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 紫微专题
// ===========================================================================

class _StarCard extends StatelessWidget {
  const _StarCard({required this.star, required this.onTopic});

  final String star;
  final ValueChanged<MjTopic> onTopic;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MjGrid.s3),
      decoration: BoxDecoration(
        color: MjColors.inkCard.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                star,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 19,
                  letterSpacing: 1.4,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(width: 7),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '${kStarSlug[star]!.toUpperCase()} · 14 STARS',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 7,
                    letterSpacing: 1,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            kStarBrief[star] ?? '',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final t in kTopics)
                GestureDetector(
                  onTap: () => onTopic(t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: MjColors.goldLine.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      border: Border.all(
                        color: MjColors.goldLine.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      '入${t.palace} · ${t.label}',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 术数总目的选取条：传统（全部 / 东玄 / 西玄）+ 柱（命 / 相 / 卜），再点一次取消
class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.tradition,
    required this.pillar,
    required this.onTradition,
    required this.onPillar,
  });

  final MjTradition? tradition;
  final MjPillar? pillar;
  final ValueChanged<MjTradition?> onTradition;
  final ValueChanged<MjPillar?> onPillar;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, bool active, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: MjGrid.s3,
              vertical: MjGrid.s2,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.pill),
              color: active ? MjColors.goldBright : Colors.transparent,
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                color: active ? MjColors.textOnGold : MjColors.textSecondary,
              ),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s3),
      child: Wrap(
        spacing: MjGrid.s2,
        runSpacing: MjGrid.s2,
        children: [
          chip('全部', tradition == null, () => onTradition(null)),
          chip('东玄', tradition == MjTradition.east,
              () => onTradition(tradition == MjTradition.east ? null : MjTradition.east)),
          chip('西玄', tradition == MjTradition.west,
              () => onTradition(tradition == MjTradition.west ? null : MjTradition.west)),
          const SizedBox(width: MjGrid.s2),
          for (final p in MjPillar.values)
            chip(pillarName(p), pillar == p,
                () => onPillar(pillar == p ? null : p)),
        ],
      ),
    );
  }
}
