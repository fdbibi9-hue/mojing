/// /comprehensive — 综合：主盘之后的时间、关系与阶段，都在这里。
///
/// 网页端 1:1 对齐：
/// - Hero：04 / SYNTHESIS · 综合档案
/// - 01 / LIFE K-LINE：人生 K 线（紫微/八字/吠陀切换 + 已排资料选择 + 全屏蜡烛图）
/// - 02 / RELATIONS & QUESTIONS：紫微合盘 + 紫微卜卦入口
/// - 03 / FIVE ENTRIES：人生五问（五个入口全部可用，结果由 engine/synthesis.dart 本地推导）
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/lifekline.dart';
import '../engine/lifekline_more.dart';
import '../engine/synthesis.dart';
import '../engine/synthesis_index.dart';
import '../engine/types.dart';
import '../engine/vedic/vedic_engine.dart';
import '../state/app_state.dart';
import '../widgets/life_kline.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'heming_page.dart';
import 'index_page.dart';
import 'synthesis_page.dart';

const List<({SynthKind kind, String title, String en, String desc})>
    _fiveEntries = [
  (
    kind: SynthKind.talent,
    title: '天赋脑图',
    en: 'TALENT MAP',
    desc: '命宫与三方四正的主星加权，拆成六类可复用的能力簇，附星曜证据。',
  ),
  (
    kind: SynthKind.checkup,
    title: '命理体检',
    en: 'LIFE CHECKUP',
    desc: '健康、关系、事业、财务四维打分，叠加煞忌冲线与弱宫失地提醒。',
  ),
  (
    kind: SynthKind.encounters,
    title: '命定三人',
    en: 'THREE ENCOUNTERS',
    desc: '按大限逐个给夫妻宫打分，选出三个关系窗口，北斗南斗定前后半段。',
  ),
  (
    kind: SynthKind.theatre,
    title: '前世剧场',
    en: 'PAST-LIFE THEATRE',
    desc: '把命宫、福德、迁移的星曜当文学母题，写成三幕短剧；明确是虚构。',
  ),
  (
    kind: SynthKind.atlas,
    title: '旺运地图',
    en: 'FORTUNE ATLAS',
    desc: '八宅命卦排九宫吉凶，再叠八字用神；床位与书桌按场景分工。',
  ),
];

class ComprehensivePage extends StatefulWidget {
  const ComprehensivePage({super.key, this.onOpenShushu});

  /// 空态引导用：跳到术数工作台去排一张盘。
  final void Function(String id)? onOpenShushu;

  @override
  State<ComprehensivePage> createState() => _ComprehensivePageState();
}

class _ComprehensivePageState extends State<ComprehensivePage> {
  KLineSystem _system = KLineSystem.ziwei;
  bool _othersOpen = false;
  int _activeHistory = 0;

  @override
  Widget build(BuildContext context) {
    // 用 of（订阅）：合盘出结果后回到本页要立刻解锁
    final state = AppScope.of(context);
    final history = state.history;
    final synastryDone = state.synastryDone;

    return MjPageShell(
      title: '综合',
      subtitle: 'SYNTHESIS',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Hero ──
          Text(
            '04 / SYNTHESIS · 综合档案',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                letterSpacing: 2.4,
                color: MjColors.goldBright.withValues(alpha: 0.82)),
          ),
          const SizedBox(height: MjGrid.s2),
          Text.rich(
            TextSpan(
              text: '把盘面之后，',
              style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 30,
                  height: 1.25,
                  color: MjColors.textPrimary),
              children: [
                TextSpan(
                  text: '摊开来看',
                  style: TextStyle(color: MjColors.goldBright),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            '排盘页只负责把盘算准。时间怎么走、关系怎么合、阶段在哪里转弯，'
            '统一放在这里。人生 K 线、紫微合盘与问事盘不再散落在排盘界面，入口只此一处。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13.5,
                height: 1.75,
                color: MjColors.textSecondary),
          ),
          const SizedBox(height: MjGrid.s6),

          // ── 01 / LIFE K-LINE ──
          _SectionHead(
            no: '01 / LIFE K-LINE',
            title: '人生 K 线，百年流年',
            desc: '用年度 OHLC 把大限、流年与喜用神压成一条可读的走势。它是算法演示，不是预言。',
          ),
          MjPaperCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('选择一份已排资料',
                    style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 20,
                        color: MjColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  history.isEmpty
                      ? '还没有排盘记录。先起一张盘，再回来看走势。'
                      : '十个命类共用同一份出生资料，切换体系即可重算。',
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted),
                ),
                const SizedBox(height: MjGrid.s3),
                // 体系切换：00 紫微斗数 + 01 其他（点开）
                Wrap(
                  spacing: MjGrid.s2,
                  runSpacing: MjGrid.s2,
                  children: [
                    _pickChip(
                      label: '00 紫微斗数',
                      active: _system == KLineSystem.ziwei,
                      onTap: () => setState(() => _system = KLineSystem.ziwei),
                    ),
                    _pickChip(
                      label: _othersOpen
                          ? '01 其他 · 收起'
                          : '01 其他 · ${KLineSystem.values.length - 1} 门',
                      active: _othersOpen,
                      onTap: () => setState(() => _othersOpen = !_othersOpen),
                    ),
                    if (_othersOpen)
                      for (final s in KLineSystem.values)
                        if (s != KLineSystem.ziwei)
                          _pickChip(
                            label: _systemName(s),
                            active: _system == s,
                            onTap: () => setState(() => _system = s),
                          ),
                  ],
                ),
                // 历史记录
                if (history.isNotEmpty) ...[
                  const SizedBox(height: MjGrid.s3),
                  Wrap(
                    spacing: MjGrid.s2,
                    runSpacing: MjGrid.s2,
                    children: [
                      for (var i = 0; i < history.length && i < 5; i++)
                        _pickChip(
                          label: _historyLabel(history[i]),
                          active: _activeHistory == i,
                          onTap: () => setState(() => _activeHistory = i),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: MjGrid.s4),
                if (history.isEmpty) ...[
                  GestureDetector(
                    onTap: widget.onOpenShushu == null
                        ? null
                        : () => widget.onOpenShushu!('ziwei'),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(MjGrid.s4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color:
                                MjColors.goldLine.withValues(alpha: 0.18)),
                      ),
                      child: Text.rich(
                        TextSpan(
                          text: '人生 K 线需要一张主盘作为底稿。\n',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 13,
                              height: 1.7,
                              color: MjColors.textMuted),
                          children: [
                            if (widget.onOpenShushu != null)
                              TextSpan(
                                text: '去排一张紫微盘 →',
                                style: TextStyle(
                                    fontFamily: MjFont.sans,
                                    fontSize: 13,
                                    color: MjColors.goldBright),
                              ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ] else ...[
                  Builder(builder: (ctx) {
                    final birth =
                        history[_activeHistory.clamp(0, history.length - 1)];
                    final data = _buildKLine(birth);
                    if (data == null) {
                      return Text(
                        '这份资料在当前体系下无法起盘，换一套主盘或重新填写出生地后再试。',
                        style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12.5,
                            color: MjColors.textMuted),
                      );
                    }
                    return LifeKLineEntry(system: _system, data: data);
                  }),
                ],
                // ── 人生五问：就放在 K 线这张卡里，共用同一份已排资料 ──
                const SizedBox(height: MjGrid.s5),
                Divider(
                  color: MjColors.goldLine.withValues(alpha: 0.16),
                  height: 1,
                ),
                const SizedBox(height: MjGrid.s4),
                Text(
                  '人生五问 · 同一份资料',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '五问与上面的 K 线读的是同一张盘、同一份出生资料；'
                  '每条结论都带证据（哪一宫、哪颗星、什么亮度），本地起算。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.7,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s3),
                _fiveGrid(history),
              ],
            ),
          ),

          const SizedBox(height: MjGrid.s6),

          // ── 02 / RELATIONS & QUESTIONS ──
          _SectionHead(
            no: '02 / RELATIONS & QUESTIONS',
            title: '关系与问事，各有其盘',
            desc: '合盘看两个人的结构，问事盘看一个问题当下的落点。它们不属于排盘页的附属按钮。',
          ),
          // 紫微合盘独占一行；其余四张指数卡排在下面
          _EntryCard(
            no: '01 / SYNASTRY',
            title: '紫微合盘',
            small: 'TWO CHARTS · ONE MIRROR',
            desc: '把两张命盘叠在一起，看夫妻宫、福德宫与四化如何互相触发。',
            status: synastryDone
                ? '已出结果 · 进入合盘 →'
                : '先出合盘结果，下面四项随之开放 →',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HemingPage()),
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          _pairGrid(
            _indexCard(IndexKind.affinity, '02', history, synastryDone),
            _indexCard(IndexKind.reunion, '03', history, synastryDone),
          ),
          const SizedBox(height: MjGrid.s3),
          _pairGrid(
            _indexCard(IndexKind.business, '04', history, synastryDone),
            _indexCard(IndexKind.friend, '05', history, synastryDone),
          ),

          const SizedBox(height: MjGrid.s6),
          Divider(color: MjColors.goldLine.withValues(alpha: 0.15), height: 1),
          const SizedBox(height: MjGrid.s4),
          Text(
            '墨荆 · SYNTHESIS · MOON LEDGER',
            style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 14,
                color: MjColors.textSecondary),
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '人生 K 线、合盘与问事均为传统文化算法演示，不构成预测、医疗、投资、法律或重大决策建议。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.7,
                color: MjColors.textMuted),
          ),
        ],
      ),
    );
  }

  /// 一张指数卡：与关系卡同款，点进去看分数与宫位依据。
  Widget _indexCard(
    IndexKind kind,
    String no,
    List<BirthInfo> history,
    bool synastryDone,
  ) {
    final ready = synastryDone && history.isNotEmpty;
    return _EntryCard(
      no: '$no / ${kind.en}',
      title: kind.label,
      small: kind.en,
      desc: kind.blurb,
      status: !synastryDone
          ? '待合盘 · 先出紫微合盘结果'
          : (history.isEmpty ? '待排盘 · 先起一张主盘' : '已开放 · 看指数 →'),
      enabled: ready,
      onTap: () {
        final birth = history[_activeHistory.clamp(0, history.length - 1)];
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => IndexPage(kind: kind, birth: birth),
          ),
        );
      },
    );
  }

  /// 两列等宽格：网页 `.moon-entry-grid` 的手机版就是两列。
  Widget _pairGrid(Widget left, Widget right) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: MjGrid.s3),
          Expanded(child: right),
        ],
      );

  /// 人生五问：两列格，与 02 的关系卡完全同款。
  Widget _fiveGrid(List<BirthInfo> history) {
    final cards = [
      for (var i = 0; i < _fiveEntries.length; i++)
        _EntryCard(
          no: '0${i + 3} / ${_fiveEntries[i].en}',
          title: _fiveEntries[i].title,
          small: _fiveEntries[i].en,
          desc: _fiveEntries[i].desc,
          status: history.isEmpty ? '待排盘 · 先起一张主盘' : '已开放 · 进入 →',
          enabled: history.isNotEmpty,
          onTap: () => _openSynthesis(_fiveEntries[i].kind),
        ),
    ];

    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s3),
            child: i + 1 < cards.length
                ? _pairGrid(cards[i], cards[i + 1])
                : _pairGrid(
                    cards[i],
                    const SizedBox.shrink(),
                  ),
          ),
      ],
    );
  }

  /// 打开五问详情：用当前选中的出生资料现算，不落库、不改历史。
  void _openSynthesis(SynthKind kind) {
    final history = AppScope.read(context).history;
    if (history.isEmpty) return;
    final birth = history[_activeHistory.clamp(0, history.length - 1)];
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SynthesisPage(kind: kind, birth: birth),
      ),
    );
  }

  String _historyLabel(BirthInfo b) {
    final name = (b.name != null && b.name!.isNotEmpty) ? '${b.name} · ' : '';
    return '$name${b.year}-${b.month}-${b.day}';
  }

  /// 按体系与出生资料重建命盘并生成 K 线。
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
        case KLineSystem.heluo:
          return buildHeluoLifeKLine(birth, state.lunar);
        case KLineSystem.western:
          return buildWesternLifeKLine(birth);
        case KLineSystem.qizheng:
          return buildQizhengLifeKLine(birth);
      }
    } catch (_) {
      return null;
    }
  }

  String _systemName(KLineSystem s) => switch (s) {
        KLineSystem.ziwei => '紫微斗数',
        KLineSystem.bazi => '四柱八字',
        KLineSystem.vedic => '吠陀占星',
        KLineSystem.wuyun => '五运六气',
        KLineSystem.huangji => '皇极经世',
        KLineSystem.yizhang => '达摩一掌经',
        KLineSystem.numerology => '数灵学',
        KLineSystem.heluo => '河洛理数',
        KLineSystem.western => '西洋占星',
        KLineSystem.qizheng => '七政四余',
      };

  Widget _pickChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? MjColors.goldLine.withValues(alpha: 0.55)
                  : MjColors.goldLine.withValues(alpha: 0.2),
            ),
            color: active ? MjColors.goldBright.withValues(alpha: 0.14) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? MjColors.goldBright : MjColors.textSecondary,
            ),
          ),
        ),
      );
}

// ── 区块头 ──────────────────────────────────────────────────

class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.no,
    required this.title,
    required this.desc,
  });

  final String no;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final idx = title.indexOf('，');
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(no,
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  letterSpacing: 2.6,
                  color: MjColors.goldBright.withValues(alpha: 0.7))),
          const SizedBox(height: MjGrid.s1),
          Text.rich(
            TextSpan(
              text: idx < 0 ? title : title.substring(0, idx),
              children: [
                if (idx >= 0) ...[
                  const TextSpan(text: '，'),
                  TextSpan(
                    text: title.substring(idx + 1),
                    style: TextStyle(color: MjColors.goldBright),
                  ),
                ],
              ],
            ),
            style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 22,
                color: MjColors.textPrimary),
          ),
          const SizedBox(height: MjGrid.s1),
          Text(desc,
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  height: 1.6,
                  color: MjColors.textMuted)),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.no,
    required this.title,
    required this.small,
    required this.desc,
    required this.status,
    this.onTap,
    this.enabled = true,
  });

  final String no;
  final String title;
  final String small;
  final String desc;
  final String status;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final split = status.indexOf(' · ');
    return Opacity(
      opacity: enabled ? 1 : 0.75,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(MjGrid.s4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: MjColors.goldLine
                    .withValues(alpha: enabled ? 0.3 : 0.15)),
            color:
                MjColors.goldBright.withValues(alpha: enabled ? 0.04 : 0.02),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(no,
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      letterSpacing: 2.2,
                      color: MjColors.textMuted)),
              const SizedBox(height: MjGrid.s2),
              Text(title,
                  style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 19,
                      color: MjColors.textPrimary)),
              const SizedBox(height: 2),
              Text(small,
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      letterSpacing: 1.4,
                      color: MjColors.textMuted)),
              const SizedBox(height: MjGrid.s2),
              Text(desc,
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      height: 1.6,
                      color: MjColors.textSecondary)),
              const SizedBox(height: MjGrid.s3),
              Text.rich(
                TextSpan(
                  text: split < 0 ? status : status.substring(0, split),
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: enabled ? MjColors.goldBright : MjColors.textMuted),
                  children: [
                    if (split >= 0)
                      TextSpan(
                        text: ' · ${status.substring(split + 3)}',
                        style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontWeight: FontWeight.w400,
                            color: MjColors.textMuted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
