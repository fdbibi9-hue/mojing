import 'dart:async';

import 'package:flutter/material.dart';

import '../core/smart_model_select.dart';
import '../data/model_tiers.dart';
import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import '../state/remote_config.dart';
import 'liquid_glass.dart';

/// 模型选择入口 + 选择面板（与「本地 / 快速 / 完整」同一套胶囊组件样式）。
///
/// 顶部为「✦ 智能推荐」卡片：展示当前场景下纯多维评分第一名的模型、综合得分、
/// 推荐理由与可展开的前 N 名备选顺位；下方按模型群组折叠分组并按评分降序展示，
/// 兼顾 80–100 款活跃模型的流畅浏览与一键切换。
class ModelGroup {
  const ModelGroup({this.tier, required this.title, required this.items});

  final MjModelTier? tier;
  final String title;
  final List<AiModel> items;
}

List<ModelGroup> groupModelsByTier(
  List<AiModel> list, {
  Map<String, int> smartScores = const {},
}) {
  final rest = list.where((m) => !m.smart).toList();
  final used = <String>{};
  final out = <ModelGroup>[];
  for (final tier in RemoteConfigService.instance.config.modelTiers) {
    final items = rest.where((m) {
      final hit = tier.labels
          .any((l) => l.toLowerCase() == m.label.toLowerCase());
      if (hit) used.add(m.label.toLowerCase());
      return hit;
    }).toList();
    if (items.isNotEmpty) {
      items.sort((a, b) =>
          (smartScores[b.id] ?? -1).compareTo(smartScores[a.id] ?? -1));
      out.add(ModelGroup(tier: tier, title: tier.name, items: items));
    }
  }
  final others = rest
      .where((m) => !used.contains(m.label.toLowerCase()))
      .toList()
    ..sort((a, b) =>
        (smartScores[b.id] ?? -1).compareTo(smartScores[a.id] ?? -1));
  if (others.isNotEmpty) {
    out.add(ModelGroup(title: '其他', items: others));
  }
  return out;
}

class ModelPickerButton extends StatelessWidget {
  const ModelPickerButton({
    super.key,
    this.scene = MjSmartScene.quick,
  });

  final MjSmartScene scene;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final displayLabel = normalizeModelDisplayLabel(state.selectedModelLabel);
    return GestureDetector(
      onTap: () => _open(context, state),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: MjColors.goldLine.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '模型 · $displayLabel',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.expand_more, size: 15, color: MjColors.textMuted),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: _ModelSheet(state: state, initialScene: scene),
      ),
    );
  }
}

class _ModelSheet extends StatefulWidget {
  const _ModelSheet({
    required this.state,
    required this.initialScene,
  });

  final AppState state;
  final MjSmartScene initialScene;

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  late Future<List<AiModel>> _future;
  late MjSmartScene _scene;
  bool _showTopCandidates = false;
  bool _refreshing = false;
  final Set<String> _expandedGroups = <String>{};
  bool _expandedInitialized = false;

  @override
  void initState() {
    super.initState();
    _scene = widget.initialScene;
    _future = const AiApi().models(token: widget.state.token);
  }

  Future<void> _manualRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    unawaited(RemoteConfigService.instance.refresh(force: true));
    final next = const AiApi().models(token: widget.state.token);
    setState(() {
      _future = next;
      _expandedInitialized = false;
    });
    try {
      await next;
    } catch (_) {
      // 错误态由 FutureBuilder 呈现
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _pickModel(String? id, String? label) async {
    await widget.state.setSelectedModel(
      id,
      label: label == null ? null : normalizeModelDisplayLabel(label),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.78;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            MjGrid.s5, MjGrid.s4, MjGrid.s5, MjGrid.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '选择解读模型',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    letterSpacing: 1.5,
                    color: MjColors.textPrimary,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _manualRefresh,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: MjGrid.s2,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      border: Border.all(color: MjColors.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 13,
                          color: MjColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _refreshing ? '刷新中' : '刷新评分',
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
                const SizedBox(width: MjGrid.s1),
                IconButton(
                  icon: Icon(Icons.close, size: 18, color: MjColors.textMuted),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: MjGrid.s2),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH - 72),
              child: ListenableBuilder(
                listenable: RemoteConfigService.instance,
                builder: (context, _) => FutureBuilder<List<AiModel>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: MjGrid.s8),
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 1.5),
                          ),
                        ),
                      );
                    }
                    final list = snap.data ?? const <AiModel>[];
                    if (list.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: MjGrid.s6),
                        child: Text(
                          '暂时未能获取模型清单，将保持智能推荐自动选模。',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: MjFont.caption,
                            color: MjColors.textMuted,
                          ),
                        ),
                      );
                    }
                    final rt = MjSmartRuntime.instance;
                    final rules = RemoteConfigService.instance.config.smartRules;
                    final ranked = rankSmartModels(
                      [
                        for (final m in list)
                          MjSmartCandidate(
                            id: m.id,
                            label: m.label,
                            smart: m.smart,
                          ),
                      ],
                      scene: _scene,
                      rules: rules,
                      user: rt.userFor(full: _scene == MjSmartScene.full),
                      cooldowns: rt.cooldowns,
                    );
                    final best = ranked.isEmpty ? null : ranked.first;
                    final topList = ranked.take(rules.topPreviewCount).toList();
                    final grouped = groupRankedByGroup(ranked, rules);
                    final selId = widget.state.selectedModelId;

                    if (!_expandedInitialized && grouped.isNotEmpty) {
                      _expandedInitialized = true;
                      _expandedGroups.clear();
                      for (var i = 0;
                          i < grouped.length && i < rules.defaultExpandedGroups;
                          i++) {
                        _expandedGroups.add(grouped[i].group);
                      }
                      if (selId != null) {
                        for (final g in grouped) {
                          if (g.items.any((it) => it.id == selId)) {
                            _expandedGroups.add(g.group);
                            break;
                          }
                        }
                      }
                    }

                    return ListView(
                      shrinkWrap: true,
                      children: [
                        _smartRecommendCard(
                          context,
                          best: best,
                          topList: topList,
                          smartSelected: selId == null,
                          selId: selId,
                        ),
                        const SizedBox(height: MjGrid.s4),
                        Row(
                          children: [
                            Text(
                              '按群组手动指定',
                              style: TextStyle(
                                fontFamily: MjFont.serif,
                                fontSize: 13,
                                letterSpacing: 1,
                                color: MjColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: MjGrid.s2),
                            Text(
                              '共 ${ranked.length} 款 · 按综合评分降序',
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 11,
                                color: MjColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: MjGrid.s2),
                        for (final g in grouped)
                          _groupSection(context, g, selId: selId),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _smartRecommendCard(
    BuildContext context, {
    required MjSmartScore? best,
    required List<MjSmartScore> topList,
    required bool smartSelected,
    required String? selId,
  }) {
    return Container(
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.outer),
        color: MjColors.surfaceSubtle,
        border: Border.all(
          color: smartSelected ? MjColors.hairlineStrong : MjColors.hairline,
          width: smartSelected ? 1.2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _pickModel(null, null),
                  child: Row(
                    children: [
                      Text(
                        '✦ 智能推荐',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 15,
                          letterSpacing: 1,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MjGrid.s2,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          color: smartSelected
                              ? MjColors.goldBright
                              : Colors.transparent,
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          smartSelected ? '当前已启用' : '点击启用',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10.5,
                            color: smartSelected
                                ? MjColors.textOnGold
                                : MjColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (best != null)
                Text(
                  '${best.score} 分',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.goldBright,
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          // 场景切换胶囊：即时预览不同场景的纯评分排序结果
          Wrap(
            spacing: MjGrid.s1,
            runSpacing: MjGrid.s1,
            children: [
              for (final s in MjSmartScene.values)
                GestureDetector(
                  onTap: () => setState(() => _scene = s),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      color: _scene == s
                          ? MjColors.goldBright
                          : MjColors.inkCard,
                      border: Border.all(
                        color: _scene == s
                            ? MjColors.goldBright
                            : MjColors.hairline,
                      ),
                    ),
                    child: Text(
                      s.label,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: _scene == s
                            ? MjColors.textOnGold
                            : MjColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (best != null) ...[
            const SizedBox(height: MjGrid.s3),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(MjGrid.s3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                color: MjColors.inkCard,
                border: Border.all(color: MjColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '首选 · ${best.label}',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: MjColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        best.summary,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in best.tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(MjRadius.pill),
                            border: Border.all(color: MjColors.hairline),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: MjGrid.s2),
            Text(
              '纯按模型基础能力、群组权重、当前场景与积分策略评分排序；真实请求遇忙自动顺延下一位。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
          if (topList.length > 1) ...[
            const SizedBox(height: MjGrid.s2),
            GestureDetector(
              onTap: () =>
                  setState(() => _showTopCandidates = !_showTopCandidates),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _showTopCandidates
                        ? '收起前 ${topList.length} 名备选顺位'
                        : '查看前 ${topList.length} 名备选顺位',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      color: MjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _showTopCandidates
                        ? Icons.expand_less
                        : Icons.expand_more,
                    size: 16,
                    color: MjColors.textMuted,
                  ),
                ],
              ),
            ),
            if (_showTopCandidates) ...[
              const SizedBox(height: MjGrid.s2),
              for (var i = 0; i < topList.length; i++)
                _rankRow(topList[i], rank: i + 1, selected: selId == topList[i].id),
            ],
          ],
        ],
      ),
    );
  }

  Widget _rankRow(
    MjSmartScore item, {
    required int rank,
    required bool selected,
  }) {
    return GestureDetector(
      onTap: () => _pickModel(item.id, item.label),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          color: selected ? MjColors.goldBright : MjColors.inkCard,
          border: Border.all(
            color: selected ? MjColors.goldBright : MjColors.hairline,
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                '第$rank位',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: selected ? MjColors.textOnGold : MjColors.goldBright,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: selected
                          ? MjColors.textOnGold
                          : MjColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${item.reason} · ${item.note}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      color: selected
                          ? MjColors.textOnGold.withValues(alpha: 0.8)
                          : MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Text(
              '${item.score}分',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 12.5,
                color: selected ? MjColors.textOnGold : MjColors.goldBright,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupSection(
    BuildContext context,
    MjSmartRankedGroup g, {
    required String? selId,
  }) {
    final expanded = _expandedGroups.contains(g.group);
    final hasSelected = selId != null && g.items.any((it) => it.id == selId);
    return Container(
      margin: const EdgeInsets.only(bottom: MjGrid.s2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.surfaceSubtle,
        border: Border.all(
          color: hasSelected ? MjColors.hairlineStrong : MjColors.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              if (expanded) {
                _expandedGroups.remove(g.group);
              } else {
                _expandedGroups.add(g.group);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s3,
                vertical: MjGrid.s2 + 2,
              ),
              child: Row(
                children: [
                  Text(
                    g.groupName,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 13.5,
                      letterSpacing: 0.8,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: MjGrid.s2),
                  Text(
                    '${g.items.length} 款 · 最高 ${g.topScore} 分',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                  if (g.tier == 'free') ...[
                    const SizedBox(width: 6),
                    Text(
                      '免费',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10.5,
                        color: MjColors.jade,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: MjColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  MjGrid.s3, 0, MjGrid.s3, MjGrid.s3),
              child: Wrap(
                spacing: MjGrid.s2,
                runSpacing: MjGrid.s2,
                children: [
                  for (final item in g.items)
                    _modelChip(item, selected: selId == item.id),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _modelChip(MjSmartScore item, {required bool selected}) {
    final suffix = item.cooling ? ' · 暂避' : '';
    return GestureDetector(
      onTap: () => _pickModel(item.id, item.label),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: selected ? MjColors.goldBright : MjColors.inkCard,
          border: Border.all(
            color: selected
                ? MjColors.goldBright
                : (item.cooling
                    ? MjColors.amber.withValues(alpha: 0.45)
                    : MjColors.goldLine.withValues(alpha: 0.3)),
          ),
        ),
        child: Text(
          '${item.label} · ${item.score}分$suffix',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            color: selected
                ? MjColors.textOnGold
                : (item.cooling ? MjColors.textMuted : MjColors.textSecondary),
          ),
        ),
      ),
    );
  }
}

/// 档位标题：款数取自当前可见（已按用户群组过滤）的实际模型数。
class ModelTierHeader extends StatelessWidget {
  const ModelTierHeader({
    super.key,
    this.tier,
    required this.title,
    required this.count,
  });

  final MjModelTier? tier;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = tier;
    final heading = Text(
      '$title · $count 款',
      style: TextStyle(
        fontFamily: MjFont.serif,
        fontSize: 13.5,
        letterSpacing: 1,
        color: MjColors.textPrimary,
      ),
    );
    if (t == null) {
      return Padding(
        padding: const EdgeInsets.only(top: MjGrid.s4, bottom: MjGrid.s2),
        child: heading,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s4, bottom: MjGrid.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              t.seal,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 12,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(width: MjGrid.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: 2),
                Text(
                  t.fit,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    height: 1.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
