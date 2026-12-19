/// 指数详情：缘分 / 复合 / 公事 / 朋友。
///
/// 一张盘、一类关系、一个 0–100 的分。页面只做三件事：
/// 把分摆出来、把参与计算的宫位摊开、把权重写清楚。
/// 不做"你们一定会复合"这种断言——权重和宫位都在，读者自己可以复核。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/synthesis_index.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

class IndexPage extends StatefulWidget {
  const IndexPage({super.key, required this.kind, required this.birth});

  final IndexKind kind;
  final BirthInfo birth;

  @override
  State<IndexPage> createState() => _IndexPageState();
}

class _IndexPageState extends State<IndexPage> {
  IndexResult? _result;
  String? _error;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    try {
      final state = AppScope.read(context);
      final chart = generateChart(
        widget.birth,
        lunar: state.lunar,
        now: DateTime.now(),
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      setState(() => _result = buildIndex(chart: chart, kind: widget.kind));
    } catch (e) {
      setState(() => _error = '起盘失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return MjPageShell(
      title: widget.kind.label,
      subtitle: '${widget.kind.en} · 本命关系底色',
      child: r == null
          ? (Uri.tryParse(_error ?? '') != null && _error != null
              ? MjEmptyView(message: '这份资料起不了盘', hint: _error)
              : const Padding(
                  padding: EdgeInsets.symmetric(vertical: MjGrid.s10),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.kind.en} / INDEX',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    letterSpacing: 2.6,
                    color: MjColors.goldBright.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                Text(
                  widget.kind.label,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 30,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                Text(
                  widget.kind.blurb,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.caption,
                    height: 1.7,
                    color: MjColors.textSecondary,
                  ),
                ),
                const SizedBox(height: MjGrid.s5),

                // 分数主体
                MjPaperCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MjGrid.s5,
                    vertical: MjGrid.s5,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${r.score}',
                                style: TextStyle(
                                  fontFamily: MjFont.mono,
                                  fontSize: 54,
                                  height: 1,
                                  color: MjColors.goldBright,
                                  fontFeatures: MjFont.tabularNums,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  '/ 100',
                                  style: TextStyle(
                                    fontFamily: MjFont.mono,
                                    fontSize: 13,
                                    color: MjColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '评级 ${r.grade}',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              color: MjColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: MjGrid.s5),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.headline,
                              style: TextStyle(
                                fontFamily: MjFont.serif,
                                fontSize: 15,
                                height: 1.5,
                                color: MjColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: MjGrid.s2),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: r.score / 100,
                                minHeight: 4,
                                backgroundColor:
                                    MjColors.goldLine.withValues(alpha: 0.18),
                                valueColor: AlwaysStoppedAnimation(
                                  MjColors.goldBright,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: MjGrid.s5),

                const MjSectionTitle(index: '01', title: '参与计算的宫位'),
                const SizedBox(height: MjGrid.s3),
                for (final row in r.rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MjGrid.s2),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 52,
                          child: Text(
                            row.palace,
                            style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 14,
                              color: MjColors.textPrimary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            row.stars,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12.5,
                              color: MjColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: MjGrid.s2),
                        SizedBox(
                          width: 96,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: row.part / 100,
                              minHeight: 3,
                              backgroundColor:
                                  MjColors.goldLine.withValues(alpha: 0.15),
                              valueColor: AlwaysStoppedAnimation(
                                row.part >= 65
                                    ? MjColors.jade
                                    : row.part >= 50
                                        ? MjColors.goldLine
                                        : MjColors.error,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: MjGrid.s2),
                        SizedBox(
                          width: 26,
                          child: Text(
                            '${row.part}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontFamily: MjFont.mono,
                              fontSize: 12,
                              color: MjColors.textMuted,
                              fontFeatures: MjFont.tabularNums,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: MjGrid.s5),
                Text(
                  r.note,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    height: 1.8,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s4),
                Text(
                  '指数是宫位强度的加权和，反映的是"这一块在盘上的先天厚薄"，'
                  '不是对具体某个人或某件事的预测。两段关系能否成，取决于两个人的选择与时序。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    height: 1.8,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s8),
              ],
            ),
    );
  }
}
