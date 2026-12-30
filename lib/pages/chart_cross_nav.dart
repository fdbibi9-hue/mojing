/// 排盘完成页跨术数互通条与切换抽屉（v2.4.6）。
///
/// 挂载于所有适用术数的排盘完成界面：
/// - 按钮 1「综合查看」：一键跳转综合档案，自动带入并严格绑定当前命主生辰。
/// - 按钮 2「切换术数」：弹出分组底部抽屉，生辰类带生辰直接重排、时间起局类带起局时间直接重排、
///   其余需手动起卦/抽牌/拍照的术数诚实标注并干净跳转入口，不造假数据。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/types.dart';
import 'bazi_page.dart';
import 'buqua_page.dart';
import 'chart_page.dart';
import 'comprehensive_page.dart';
import 'heming_page.dart';
import 'methods/method_pages.dart';
import 'vedic_page.dart';
import '../state/app_state.dart';
import '../widgets/surface.dart';

/// 切换目标的三大分组。
enum ChartSwitchGroup {
  birth('生辰命理', '同生辰直接重排'),
  moment('时间起局', '同时刻直接重排'),
  other('其他术数', '进入对应起局 / 抽牌 / 拍照页');

  const ChartSwitchGroup(this.title, this.hint);
  final String title;
  final String hint;
}

/// 当前排盘页携带的上下文，用于无感跳转至综合页或其他术数。
class ChartSwitchContext {
  const ChartSwitchContext({
    required this.currentMethodId,
    this.birth,
    this.moment,
    this.hourBranch,
    this.question,
  });

  /// 当前术数 id（如 ziwei / bazi / vedic / qimen / meihua / astrology ...）。
  final String currentMethodId;

  /// 当前命主生辰（生辰类排盘页直接传入；非生辰类可留空，跳转时自动回退至最近命主）。
  final BirthInfo? birth;

  /// 当前起局时刻（时间起局类直接传入；留空时默认取此刻）。
  final DateTime? moment;

  /// 当前起局时辰地支索引 0=子 … 11=亥。
  final int? hourBranch;

  /// 当前问事主题（如有）。
  final String? question;

  /// 将 24 小时制钟点换算为十二时辰索引（23:00-00:59 为子时 0）。
  static int hourBranchFromClockHour(int clockHour) {
    final normalized = ((clockHour % 24) + 24) % 24;
    return ((normalized + 1) ~/ 2) % 12;
  }

  /// 解析实际使用的起局时刻。
  DateTime resolvedMoment([DateTime? fallbackNow]) =>
      moment ?? fallbackNow ?? DateTime.now();

  /// 解析实际使用的时辰地支索引。
  int resolvedHourBranch([DateTime? fallbackNow]) =>
      hourBranch ?? hourBranchFromClockHour(resolvedMoment(fallbackNow).hour);

  /// 优先用当前排盘生辰，否则回退到全局最近命主。
  BirthInfo? resolvedBirth(BirthInfo? fallbackBirth) => birth ?? fallbackBirth;
}

/// 一门可切换的目标术数。
class ChartSwitchTarget {
  const ChartSwitchTarget({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.group,
    this.autoCastOnBirth = false,
    this.autoCastOnMoment = false,
    this.manualNote,
  });

  final String id;
  final String name;
  final String subtitle;
  final ChartSwitchGroup group;
  final bool autoCastOnBirth;
  final bool autoCastOnMoment;

  /// 无法自动带参重排时的诚实说明（如「需手动抽牌」「需拍照上传」）。
  final String? manualNote;

  /// 在给定上下文下是否支持一键带参自动重排。
  bool canAutoCast(BirthInfo? effectiveBirth) {
    if (autoCastOnBirth) return effectiveBirth != null;
    if (autoCastOnMoment) return true;
    return false;
  }
}

/// 全量可切换术数清单（按生辰 / 时间起局 / 其他分组）。
const List<ChartSwitchTarget> kChartSwitchTargets = [
  // ── 生辰命理（10 门，同生辰一键重排）──
  ChartSwitchTarget(
    id: 'ziwei',
    name: '紫微斗数',
    subtitle: '十二宫与主星四化',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'bazi',
    name: '八字命理',
    subtitle: '四柱干支、五行与大运',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'vedic',
    name: '印度吠陀',
    subtitle: '恒星黄道与 Dasha 运期',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'astrology',
    name: '西洋占星',
    subtitle: '回归黄道与行星相位',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'qizheng',
    name: '七政四余',
    subtitle: '十一曜落宿与宫位',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'qizheng-bu',
    name: '七政补',
    subtitle: '七政落宫与四余补遗',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'heluo',
    name: '河洛理数',
    subtitle: '纳甲化数与元堂爻',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'yizhangjing',
    name: '达摩一掌经',
    subtitle: '寅上起月与十二天星',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'chenggu',
    name: '袁天罡称骨',
    subtitle: '四柱称重与骨重歌诀',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),
  ChartSwitchTarget(
    id: 'numerology',
    name: '数灵学',
    subtitle: '生命灵数与个人流年',
    group: ChartSwitchGroup.birth,
    autoCastOnBirth: true,
  ),

  // ── 时间起局（11 门，同时刻一键重排）──
  ChartSwitchTarget(
    id: 'qimen',
    name: '奇门遁甲',
    subtitle: '时家转盘九宫八门',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'meihua',
    name: '梅花易数',
    subtitle: '时间起卦与体用生克',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'daliuren',
    name: '大六壬',
    subtitle: '月将加时四课三传',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'taiyi',
    name: '太乙神数',
    subtitle: '积年推局与主客算',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'xiaoliuren',
    name: '小六壬',
    subtitle: '月日时三宫速断',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'buqua',
    name: '紫微卜卦',
    subtitle: '即时起盘看用神宫',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: false,
    manualNote: '带入问事起卦',
  ),
  ChartSwitchTarget(
    id: 'huangli',
    name: '黄历择吉',
    subtitle: '建除十二神与二十八宿',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'huangji',
    name: '皇极经世',
    subtitle: '元会运世推演',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'wuyun',
    name: '五运六气',
    subtitle: '岁运太过不及与司天',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'rune',
    name: '如尼占卜',
    subtitle: '二十四符三符阵',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),
  ChartSwitchTarget(
    id: 'dice',
    name: '骰子占卜',
    subtitle: '行星星座宫位三重骰',
    group: ChartSwitchGroup.moment,
    autoCastOnMoment: true,
  ),

  // ── 其他术数（需手动起卦 / 抽牌 / 拍照，干净跳转入口）──
  ChartSwitchTarget(
    id: 'heming',
    name: '紫微合盘',
    subtitle: '双人关系与五行互补',
    group: ChartSwitchGroup.other,
    manualNote: '需双人生辰',
  ),
  ChartSwitchTarget(
    id: 'liuyao',
    name: '六爻',
    subtitle: '京房八宫纳甲六亲',
    group: ChartSwitchGroup.other,
    manualNote: '需报数/摇卦',
  ),
  ChartSwitchTarget(
    id: 'jinkou',
    name: '金口诀',
    subtitle: '地分将神贵神人元',
    group: ChartSwitchGroup.other,
    manualNote: '需报数起课',
  ),
  ChartSwitchTarget(
    id: 'tarot',
    name: '塔罗',
    subtitle: '78 牌多牌阵抽牌',
    group: ChartSwitchGroup.other,
    manualNote: '需手动抽牌',
  ),
  ChartSwitchTarget(
    id: 'lenormand',
    name: '雷诺曼',
    subtitle: '36 牌组合断义',
    group: ChartSwitchGroup.other,
    manualNote: '需手动抽牌',
  ),
  ChartSwitchTarget(
    id: 'lingqian',
    name: '灵签',
    subtitle: '签筒摇签问运',
    group: ChartSwitchGroup.other,
    manualNote: '需摇签',
  ),
  ChartSwitchTarget(
    id: 'xuankong',
    name: '玄空飞星',
    subtitle: '运星山星向星三盘',
    group: ChartSwitchGroup.other,
    manualNote: '需选坐向',
  ),
  ChartSwitchTarget(
    id: 'bazhai',
    name: '八宅',
    subtitle: '命卦宅卦九星方位',
    group: ChartSwitchGroup.other,
    manualNote: '需选坐向',
  ),
  ChartSwitchTarget(
    id: 'name',
    name: '姓名五格',
    subtitle: '五格三才笔画数理',
    group: ChartSwitchGroup.other,
    manualNote: '需填姓名',
  ),
  ChartSwitchTarget(
    id: 'mianxiang',
    name: '面相',
    subtitle: '三停五官十二宫气色',
    group: ChartSwitchGroup.other,
    manualNote: '需拍照上传',
  ),
  ChartSwitchTarget(
    id: 'shouxiang',
    name: '手相',
    subtitle: '三大主线与八大掌丘',
    group: ChartSwitchGroup.other,
    manualNote: '需拍照上传',
  ),
  ChartSwitchTarget(
    id: 'dream',
    name: '解梦',
    subtitle: '述梦取象解析',
    group: ChartSwitchGroup.other,
    manualNote: '需描述梦境',
  ),
  ChartSwitchTarget(
    id: 'cezi',
    name: '测字拆字',
    subtitle: '字形偏旁笔画取象',
    group: ChartSwitchGroup.other,
    manualNote: '需输入汉字',
  ),
  ChartSwitchTarget(
    id: 'horary-astro',
    name: '卜卦占星',
    subtitle: '问事时刻星盘断应期',
    group: ChartSwitchGroup.other,
    manualNote: '需填写问事',
  ),
  ChartSwitchTarget(
    id: 'electional',
    name: '择时占星',
    subtitle: '重要事项择吉时刻',
    group: ChartSwitchGroup.other,
    manualNote: '需填写事项',
  ),
];

/// 按分组筛选目标术数（自动排除当前所在术数，纯函数便于单测）。
List<ChartSwitchTarget> switchTargetsForGroup(
  ChartSwitchGroup group, {
  required String excludeMethodId,
}) {
  return kChartSwitchTargets
      .where((t) => t.group == group && t.id != excludeMethodId)
      .toList(growable: false);
}

/// 解析当前生效命主生辰并记为最近命主，同时触发轻触感。
BirthInfo? _rememberEffectiveBirth(
  BuildContext context,
  ChartSwitchContext ctx,
) {
  final state = AppScope.maybeRead(context);
  final effectiveBirth = ctx.resolvedBirth(state?.lastBirth);
  if (effectiveBirth != null && state != null) {
    state.rememberBirth(effectiveBirth);
  }
  state?.triggerHaptic();
  return effectiveBirth;
}

/// 跳转到指定目标术数（保留返回栈，不破坏原页面排盘与解读状态）。
void navigateToChartTarget(
  BuildContext context,
  ChartSwitchTarget target,
  ChartSwitchContext ctx,
) {
  final effectiveBirth = _rememberEffectiveBirth(context, ctx);

  final Widget page;
  switch (target.id) {
    case 'ziwei':
      page = ChartPage(
        initial: effectiveBirth,
        autoCast: effectiveBirth != null,
      );
    case 'bazi':
      page = BaziPage(
        initial: effectiveBirth,
        autoCast: effectiveBirth != null,
      );
    case 'vedic':
      page = VedicPage(
        initial: effectiveBirth,
        autoCast: effectiveBirth != null,
      );
    case 'heming':
      page = const HemingPage();
    case 'buqua':
      page = BuquaPage(initialQuestion: ctx.question);
    default:
      final moment = ctx.resolvedMoment();
      final hourBranch = ctx.resolvedHourBranch(moment);
      page = buildMethodPage(
        target.id,
        initialBirth: target.autoCastOnBirth ? effectiveBirth : null,
        initialMoment: target.autoCastOnMoment ? moment : null,
        initialHourBranch: target.autoCastOnMoment ? hourBranch : null,
        initialQuestion: ctx.question,
        autoCast: target.canAutoCast(effectiveBirth),
      );
  }

  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

/// 排盘完成页的统一互通栏：「综合查看」+「切换术数」。
class ChartCrossNavBar extends StatelessWidget {
  const ChartCrossNavBar({super.key, required this.switchContext});

  final ChartSwitchContext switchContext;

  void _openComprehensive(BuildContext context) {
    final effectiveBirth = _rememberEffectiveBirth(context, switchContext);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ComprehensivePage(initialBirth: effectiveBirth),
      ),
    );
  }

  void _openSwitchSheet(BuildContext context) {
    final state = AppScope.maybeRead(context);
    final effectiveBirth = switchContext.resolvedBirth(state?.lastBirth);
    state?.triggerHaptic();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _ChartSwitchSheet(
        switchContext: switchContext,
        effectiveBirth: effectiveBirth,
        onSelect: (target) {
          Navigator.of(sheetCtx).pop();
          navigateToChartTarget(context, target, switchContext);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.maybeOf(context);
    final effectiveBirth = switchContext.resolvedBirth(state?.lastBirth);
    final hasBirth = effectiveBirth != null;

    return MjPaperCard(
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
                Icons.explore_outlined,
                size: 16,
                color: MjColors.goldBright,
              ),
              const SizedBox(width: MjGrid.s2),
              Expanded(
                child: Text(
                  hasBirth ? '延展参看 · 已带入当前盘面上下文' : '延展参看 · 一键切换其他术数对照',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Expanded(
                child: _NavPillButton(
                  key: const ValueKey('cross-nav-comprehensive'),
                  icon: Icons.auto_awesome_mosaic_outlined,
                  label: '综合查看',
                  primary: true,
                  onTap: () => _openComprehensive(context),
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              Expanded(
                child: _NavPillButton(
                  key: const ValueKey('cross-nav-switch'),
                  icon: Icons.swap_horiz_rounded,
                  label: '切换术数',
                  primary: false,
                  onTap: () => _openSwitchSheet(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NavPillButton extends StatelessWidget {
  const _NavPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: primary ? MjColors.goldBright : MjColors.inkRaised,
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: primary
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.45),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: primary ? MjColors.textOnGold : MjColors.goldBright,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: primary ? MjColors.textOnGold : MjColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartSwitchSheet extends StatelessWidget {
  const _ChartSwitchSheet({
    required this.switchContext,
    required this.effectiveBirth,
    required this.onSelect,
  });

  final ChartSwitchContext switchContext;
  final BirthInfo? effectiveBirth;
  final ValueChanged<ChartSwitchTarget> onSelect;

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.78;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: MjColors.dialogFace,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(MjRadius.outer),
        ),
        border: Border(
          top: BorderSide(
            color: MjColors.goldLine.withValues(alpha: 0.35),
            width: 0.9,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: MjGrid.s2),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: MjColors.goldLine.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(MjRadius.pill),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MjGrid.s5,
                MjGrid.s3,
                MjGrid.s3,
                MjGrid.s2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '切换其他术数',
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          effectiveBirth != null
                              ? '生辰类自动带入当前命主重排，时间类带入起局时刻'
                              : '时间起局类自动带入当前时刻，其余术数直达入口',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: MjColors.textMuted,
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  MjGrid.s4,
                  MjGrid.s1,
                  MjGrid.s4,
                  MjGrid.s6,
                ),
                children: [
                  for (final group in ChartSwitchGroup.values) ...[
                    _buildGroupSection(group),
                    const SizedBox(height: MjGrid.s4),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupSection(ChartSwitchGroup group) {
    final targets = switchTargetsForGroup(
      group,
      excludeMethodId: switchContext.currentMethodId,
    );
    if (targets.isEmpty) return const SizedBox.shrink();

    final groupBadge = switch (group) {
      ChartSwitchGroup.birth => effectiveBirth != null ? '自动带生辰重排' : '需填写生辰',
      ChartSwitchGroup.moment => '自动带时刻重排',
      ChartSwitchGroup.other => '干净进入起局',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              group.title,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Text(
              groupBadge,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                color: MjColors.goldBright,
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s2),
        Wrap(
          spacing: MjGrid.s2,
          runSpacing: MjGrid.s2,
          children: [
            for (final t in targets)
              _TargetTile(
                target: t,
                autoReady: t.canAutoCast(effectiveBirth),
                onTap: () => onSelect(t),
              ),
          ],
        ),
      ],
    );
  }
}

class _TargetTile extends StatelessWidget {
  const _TargetTile({
    required this.target,
    required this.autoReady,
    required this.onTap,
  });

  final ChartSwitchTarget target;
  final bool autoReady;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = autoReady ? '直接重排' : (target.manualNote ?? '进入排盘');
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 156,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2 + 2,
        ),
        decoration: BoxDecoration(
          color: MjColors.inkCard,
          borderRadius: BorderRadius.circular(MjRadius.inner),
          border: Border.all(
            color: autoReady
                ? MjColors.goldLine.withValues(alpha: 0.42)
                : MjColors.goldLine.withValues(alpha: 0.2),
            width: 0.8,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    target.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  badge,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10,
                    color: autoReady ? MjColors.goldBright : MjColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              target.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
