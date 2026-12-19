import 'package:flutter/material.dart';

import '../data/model_tiers.dart';
import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import 'liquid_glass.dart';

/// 模型选择入口 + 选择面板（与「本地 / 快速 / 完整」同一套胶囊组件样式）。
///
/// 面板里「智能」永远排第一（✦ 智能 · 自动换源）；其余模型按 7 个档位分组
/// （轻羽 / 衡山 / 长河 / 重岳 / 星槎 / 磐石 / 汉风），只按适合场景分组，
/// 不调整思考强度；服务端新增的未分档模型放到末尾「其他」。
/// 按当前可见（群组过滤后的）模型动态分组：款数永远等于实际可选数量。
class ModelGroup {
  const ModelGroup({this.tier, required this.title, required this.items});

  final MjModelTier? tier;
  final String title;
  final List<AiModel> items;
}

List<ModelGroup> groupModelsByTier(List<AiModel> list) {
  final rest = list.where((m) => !m.smart).toList();
  final used = <String>{};
  final out = <ModelGroup>[];
  for (final tier in kModelTiers) {
    final items = rest.where((m) {
      final hit = tier.labels
          .any((l) => l.toLowerCase() == m.label.toLowerCase());
      if (hit) used.add(m.label.toLowerCase());
      return hit;
    }).toList();
    if (items.isNotEmpty) {
      out.add(ModelGroup(tier: tier, title: tier.name, items: items));
    }
  }
  final others = rest
      .where((m) => !used.contains(m.label.toLowerCase()))
      .toList();
  if (others.isNotEmpty) {
    out.add(ModelGroup(title: '其他', items: others));
  }
  return out;
}

class ModelPickerButton extends StatelessWidget {
  const ModelPickerButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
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
              '模型 · ${state.selectedModelLabel}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.expand_more,
                size: 15, color: MjColors.textMuted),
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
        child: _ModelSheet(state: state),
      ),
    );
  }
}

class _ModelSheet extends StatefulWidget {
  const _ModelSheet({required this.state});

  final AppState state;

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  late Future<List<AiModel>> _future;

  @override
  void initState() {
    super.initState();
    _future = const AiApi().models(token: widget.state.token);
  }

  @override
  Widget build(BuildContext context) {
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
                  '选择模型',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 18,
                    color: MjColors.textPrimary,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Icon(Icons.close,
                      size: 18, color: MjColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: MjGrid.s2),
            Text(
              '只展示你所在模型群组可用的模型；若启用「智能」则为自动换源入口，其余模型按 7 个档位分组。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            Flexible(
              child: FutureBuilder<List<AiModel>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return Padding(
                      padding: EdgeInsets.symmetric(vertical: MjGrid.s6),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: MjColors.goldLine,
                          ),
                        ),
                      ),
                    );
                  }
                  final list = snap.data ?? const <AiModel>[];
                  if (list.isEmpty) {
                    return Padding(
                      padding: EdgeInsets.symmetric(vertical: MjGrid.s6),
                      child: Text(
                        '模型清单暂时拉不到（网络问题），当前仍可用「智能」。',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: MjFont.tiny,
                          color: MjColors.textMuted,
                        ),
                      ),
                    );
                  }
                  final smart = list.where((m) => m.smart).toList();
                  final groups = groupModelsByTier(list);
                  final sections = <Widget>[];
                  for (final g in groups) {
                    sections.add(ModelTierHeader(
                      tier: g.tier,
                      title: g.title,
                      count: g.items.length,
                    ));
                    sections.add(Wrap(
                      spacing: MjGrid.s2,
                      runSpacing: MjGrid.s2,
                      children: [for (final m in g.items) _chip(context, m)],
                    ));
                  }
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: MjGrid.s2,
                          runSpacing: MjGrid.s2,
                          children: [
                            for (final m in smart) _chip(context, m),
                          ],
                        ),
                        const SizedBox(height: MjGrid.s2),
                        ...sections,
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, AiModel m) {
    final selId = widget.state.selectedModelId;
    final selected = m.smart ? selId == null : selId == m.id;
    // 只写模型名字，不带供应商（hint 是供应商来源）。
    final label = m.smart ? '✦ 智能' : m.label;
    return GestureDetector(
      onTap: () async {
        await widget.state.setSelectedModel(m.smart ? null : m.id,
            label: m.smart ? null : m.label);
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: selected ? MjColors.goldBright : Colors.transparent,
          border: Border.all(
            color: MjColors.goldLine.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            color: selected ? MjColors.textOnGold : MjColors.textSecondary,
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
