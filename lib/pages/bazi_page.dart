/// 子平八字：四柱 → 十神 → 藏干 → 大运 → 流年。
///
/// 与紫微同理：先给盘面，再给解读。八字的信息密度比紫微低，
/// 所以四柱可以做得很大——一屏之内看完最好。
library;

import '../ui_kit.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/bazi/bazi_engine.dart';
import '../data/chart_knowledge.dart';
import '../engine/iztro/constants.dart'
    show kHeavenlyStems, kHourNames, fixIndex;
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../data/local_templates.dart';
import '../widgets/method_intro.dart';
import '../widgets/interpret_result.dart';
import '../widgets/interpret_session.dart';
import '../widgets/followup_panel.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import 'chart_cross_nav.dart';
import '../widgets/forms.dart';
import '../widgets/page_shell.dart';
import '../widgets/vip1_group_dialog.dart';
import '../widgets/chart_knowledge_links.dart';
import 'dataset_page.dart';
import '../widgets/pan_board.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import '../engine/local_conclusion.dart';
import '../widgets/local_conclusion_card.dart';
import '../widgets/chart_guide.dart';
import 'auth_page.dart';
import '../state/copy_text.dart';

class BaziPage extends StatefulWidget {
  const BaziPage({super.key, this.initial, this.autoCast = false});

  final BirthInfo? initial;
  final bool autoCast;

  @override
  State<BaziPage> createState() => _BaziPageState();
}

class _BaziPageState extends State<BaziPage> {
  final AiApi _ai = const AiApi();
  BaziChart? _chart;

  /// 解读档位（本地 / 快速 / 完整）
  InterpretMode _mode = InterpretMode.quick;

  String? _error;
  bool _busy = false;
  final InterpretCache _interp = InterpretCache();
  int? _openDaYun;

  @override
  void initState() {
    super.initState();
    if (widget.autoCast && widget.initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _chart != null) return;
        _cast(widget.initial!);
      });
    }
  }

  static const List<String> _baziSuggestions = [
    '结合五行强弱，说说我适合怎样开运与安排方向？',
    '当前大运与近三年流年的节奏如何把握？',
    '事业行业选择与财运有哪些倾向？',
    '感情婚姻与正缘时机怎么看？',
  ];

  static const Map<String, List<String>> _baziCategories = {
    '喜用开运': [
      '日主喜用神与开运方向怎么取？请结合月令与五行强弱说明',
      '五行偏旺或偏弱时，日常作息与方位有何参考？',
    ],
    '大运流年': [
      '当前大运与近三年流年的节奏如何把握？',
      '下一步大运交接前后要注意什么？',
    ],
    '事业财运': [
      '事业行业选择与财运有哪些倾向？',
      '近期求财适合进取还是守成？',
    ],
    '感情婚姻': [
      '感情婚姻与正缘时机怎么看？',
      '夫妻宫与配偶星给我哪些相处建议？',
    ],
  };

  static const List<String> _baziExtra = [
    '健康与作息方面需要注意什么？',
    '学业或技能提升有哪些方向？',
    '六亲关系中我该如何更好沟通？',
    '把上面的建议整理成具体行动清单',
  ];

  void _cast(BirthInfo birth) {
    final state = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
      _interp.clear();
      _openDaYun = null;
    });
    try {
      // 八字以节气立年月，起运岁需要交节时刻；本版未取节气表，
      // 起运按 3 岁估算并在界面上明示——宁可说"估算"，也不装作精确。
      final chart = BaziEngine.build(
        birth,
        lunar: state.lunar,
        now: DateTime.now(),
      );
      state.rememberBirth(birth, kind: 'bazi');
      setState(() {
        _chart = chart;
        _busy = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) maybeShowVip1GroupPicker(context);
      });
    } on MjEngineException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = '排盘失败：$e';
        _busy = false;
      });
    }
  }

  Future<void> _copyChart(BaziChart c) async {
    AppScope.read(context).triggerHaptic();
    await copyToClipboard(composeBaziChartText(c));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制八字盘面摘要',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _interpret({InterpretMode? mode}) async {
    final chart = _chart;
    if (chart == null) return;
    final m = mode ?? _mode;
    final state = AppScope.read(context);
    if (!state.isLoggedIn) {
      setState(() => _interp.setError(m, '解读需要登录'));
      return;
    }
    setState(() {
      _interp.setBusy(m, true);
      _interp.setError(m, null);
    });
    final reqId = _interp.requestIdFor(m, newRequestId);
    var ok = false;
    try {
      final res = await _ai.interpretBazi(
        token: state.token!,
        chart: chart.toJson(),
        mode: m,
        modelId: state.selectedModelId?.toString(),
        requestId: reqId,
        onProgress: (p) {
          if (mounted && _interp.isBusy(m)) {
            setState(() => _interp.setProgress(m, p));
          }
        },
      );
      if (!mounted || _chart != chart) return;
      ok = res.ok;
      setState(() {
        if (res.ok) {
          _interp.setSuccess(m, res.text);
        } else {
          _interp.setError(m, res.error ?? '解读失败');
        }
      });
      if (res.ok) {
        AiHistoryStore.add(
          method: 'bazi',
          title: '四柱八字',
          mode: m.key,
          text: res.text,
          person: chart.birthInfo.name ?? '未命名',
          model: state.selectedModelId?.toString(),
          scope: state.user?.id ?? 'guest',
        );
      }
    } catch (e) {
      if (mounted && _chart == chart) {
        setState(() => _interp.setError(m, friendlyAiError(e, fallback: '解读暂时未完成，请稍后再试。')));
      }
    } finally {
      if (mounted) {
        setState(() => _interp.finish(m, reqId, success: ok));
      }
    }
  }

  /// 本地模板（离线，不耗积分）：交给共用的长文模板（≥1000 字）。


  /// 切换解读档位：只切换展示，已有结果直接显示；绝不自动发起解读。
  void _switchMode(InterpretMode m) {
    if (_mode == m) return;
    setState(() => _mode = m);
  }

  @override
  Widget build(BuildContext context) {
    return MjPageShell(
      title: '子平八字',
      subtitle: _chart == null ? '输入出生信息' : '四柱 · 十神 · 大运',
      actions: [
        if (_chart != null)
          TextButton(
            onPressed: () => setState(() {
              _chart = null;
              _interp.clear();
              _openDaYun = null;
            }),
            child: Text(
              '重排',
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
          if (_error != null) MjNotice(text: _error!, tone: MjNoticeTone.error),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s12),
              child: MjLoading(message: '排盘中'),
            )
          else if (_chart == null) ...[
            const MethodIntroCard(methodId: 'bazi', name: '子平八字', subtitle: '四柱 · 十神 · 大运'),
            BirthForm(initial: widget.initial ?? AppScope.read(context).lastBirth, onSubmit: _cast),
          ] else
            _result(_chart!),
        ],
      ),
    );
  }

  Widget _result(BaziChart c) {
    final state = AppScope.read(context);
    final aiText = _interp.textFor(_mode);
    final aiError = _interp.errorFor(_mode);
    final aiBusy = _interp.isBusy(_mode);
    final stemName = kHeavenlyStems[fixIndex(c.dayMaster, 10)];
    final conclusion = concludeBazi(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocalConclusionCard(
          conclusion: conclusion,
          onStartGuide: () => showChartGuide(
            context,
            title: '带我看懂这张八字盘',
            steps: [
              ChartGuideStep(
                title: '先看日主',
                body: '日主 $stemName（${c.dayMasterElement}）代表你自己。${c.strengthNote}',
              ),
              ChartGuideStep(
                title: '再看四柱',
                body: '年柱看大环境与长辈，月柱看成长与事业气场，日柱是自己与配偶，时柱看子女与晚年。',
              ),
              ChartGuideStep(
                title: '五行强弱 · 怎么用',
                body: _xiYongHint(c.strengthNote),
              ),
              ChartGuideStep(
                title: '最后看大运流年',
                body: '原局定底色，大运定十年舞台，流年定当年节奏。先懂原局，再谈岁运更稳妥。',
              ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        _WuXingXiYongCard(chart: c, hint: _xiYongHint(c.strengthNote)),
        const SizedBox(height: MjGrid.s3),
        MjBoardTitle(
          caption: 'BA ZI · 四柱八字',
          title: c.fourPillars.join(' '),
          subtitle: '日主 $stemName（${c.dayMasterElement}）· ${c.strengthNote}',
        ),
        const SizedBox(height: MjGrid.s3),
        Align(
          alignment: Alignment.centerRight,
          child: MjCopyCapsule(
            key: const ValueKey('bazi-copy-chart'),
            label: '复制八字盘',
            onTap: () => _copyChart(c),
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('bazi-detail-expand'),
            initiallyExpanded: true,
            tilePadding: EdgeInsets.zero,
            title: Text(
              '详细盘面（四柱 · 藏干 · 大运，可收起）',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MjColors.textSecondary,
              ),
            ),
            children: [
        MjBoard(
          children: [
            MjBoardBlock(
              title: '四柱',
              child: MjBoardCells(
                cols: 4,
                minCellHeight: 62,
                cells: [
                  for (final p in c.pillars)
                    MjBoardCellData(
                      head: p.label,
                      main: p.ganZhi,
                      sub: '${p.tenGod.label} · ${p.naYin}',
                      accent: p == c.day,
                    ),
                ],
              ),
            ),
            MjBoardBlock(
              title: '藏干',
              child: MjBoardCells(
                cols: 4,
                cells: [
                  for (final p in c.pillars)
                    MjBoardCellData(
                      head: p.label,
                      main: p.hiddenStems
                          .map((s) => kHeavenlyStems[fixIndex(s, 10)])
                          .join(' '),
                      sub: p.hiddenTenGods.map((t) => t.label).join(' '),
                    ),
                ],
              ),
            ),
            MjBoardBlock(
              title: '五行（本气 1.0 · 中气 0.5 · 余气 0.3）',
              child: MjBoardCells(
                cols: 5,
                cells: [
                  for (final e in kElements)
                    MjBoardCellData(
                      head: e,
                      main: (c.elementCounts[e] ?? 0).toStringAsFixed(1),
                    ),
                ],
              ),
            ),
            MjBoardBlock(
              title: '大运 · ${c.forward ? '顺排' : '逆排'} · ${c.startAge} 岁起运'
                  '${c.startAgeEstimated ? '（估算）' : ''}',
              child: _DaYunTimeline(
                chart: c,
                openIndex: _openDaYun,
                onToggle: (i) {
                  AppScope.read(context).triggerHaptic();
                  setState(() => _openDaYun = _openDaYun == i ? null : i);
                },
              ),
            ),
            MjBoardBlock(
              title: '流年',
              child: MjBoardCells(
                cols: 4,
                cells: [
                  for (final y in c.liuNianList)
                    MjBoardCellData(
                      head: y.isCurrent ? '${y.year} · 今年' : '${y.year}',
                      main: y.ganZhi,
                      sub: y.tenGod.label,
                      accent: y.isCurrent,
                    ),
                ],
              ),
            ),
            MjBoardBlock(
              title: '口径',
              child: MjBoardText(
                lines: [
                  '八字以节气立年月（与紫微的农历口径分开）。'
                  '${c.startAgeEstimated ? '起运岁为估算值（3 岁折中），未取精确交节时刻。' : '起运岁按交节时刻计算。'}'
                  '五行按四柱干支汇总，作为阅读参考。'
                  '强弱只做粗略参考，不给唯一标准答案——各流派看法不同，请结合自身情况理解。',
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s4),
        _FiveElementCard(chart: c),
        const SizedBox(height: MjGrid.s4),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        ChartCrossNavBar(
          switchContext: ChartSwitchContext(
            currentMethodId: 'bazi',
            birth: c.birthInfo,
          ),
        ),
        const SizedBox(height: MjGrid.s6),
        InterpretSessionPanel(
          mode: _mode,
          onModeChanged: _switchMode,
          system: 'standard',
          rewards: state.rewards,
          fullEnabled: false,
          methodId: 'bazi',
          fullHint: '八字暂未收录完整口径资料',
          error: aiError,
          loggedIn: state.isLoggedIn,
          onLogin: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AuthPage()),
          ),
          busy: aiBusy,
          progress: _interp.progressFor(_mode),
          progressLabel: '四柱八字 · AI 解读生成中',
          text: aiText,
          resultTitle: '四柱八字 · ${_mode.label}',
          onStart: () => _interpret(),
          followUp: (!aiBusy &&
                  aiText != null &&
                  aiText.trim().isNotEmpty &&
                  _chart != null)
              ? FollowUpPanel(
                  key: ValueKey('bazi-followup-${_mode.key}-${aiText.hashCode}'),
                  suggestions: _baziSuggestions,
                  suggestionCategories: _baziCategories,
                  extraSuggestions: _baziExtra,
                  hintText: '针对这个八字命局继续追问…',
                  baseMessages: [
                    {'role': 'user', 'content': '请解读这个八字命局（${_mode.label}）'},
                    {'role': 'assistant', 'content': aiText},
                  ],
                  onAsk: (question, history, {required requestId, onProgress}) {
                    final st = AppScope.read(context);
                    return _ai.interpretBazi(
                      token: st.token ?? '',
                      chart: _chart!.toJson(),
                      mode: _mode,
                      modelId: st.selectedModelId?.toString(),
                      history: history,
                      followUp: true,
                      requestId: requestId,
                      onProgress: onProgress,
                    );
                  },
                  onTurnCompleted: (q, ans, modelId) {
                    AiHistoryStore.add(
                      method: 'bazi',
                      title: '四柱八字 · 追问',
                      person: _chart?.birthInfo.name ?? '未命名',
                      mode: _mode.key,
                      text: '问：$q\n\n$ans',
                      model: modelId,
                      scope: AppScope.read(context).user?.id ?? 'guest',
                    );
                  },
                )
              : null,
        ),
        const SizedBox(height: MjGrid.s4),
        ChartKnowledgeLinks(
          terms: baziKnowledgeTerms(_chart!),
          onTap: _openKnowledgeTerm,
        ),
        const SizedBox(height: MjGrid.s8),
      ],
    );
  }

  void _openKnowledgeTerm(ChartKnowledgeTerm term) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DatasetPage(
          initialId: term.datasetId ?? 'bazi',
          initialQuery: term.query,
        ),
      ),
    );
  }
}

class _FiveElementCard extends StatelessWidget {
  const _FiveElementCard({required this.chart});

  final BaziChart chart;

  @override
  Widget build(BuildContext context) {
    final counts = chart.elementCounts;
    var total = 0.0;
    for (final e in kElements) {
      total += counts[e] ?? 0;
    }
    if (total <= 0) total = 1;
    final xiYong = _xiYongHint(chart.strengthNote);

    return RepaintBoundary(
      child: Container(
      key: const ValueKey('bazi-wuxing-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: MjColors.inkCard.withValues(alpha: 0.55),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '五行能量分布',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 14,
              letterSpacing: 1.2,
              color: MjColors.goldLine,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '按四柱天干与藏干加权：本气 1.0 · 中气 0.5 · 余气 0.3',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          for (final e in kElements) ...[
            _ElementBar(
              element: e,
              value: counts[e] ?? 0,
              total: total,
              highlight: e == chart.dayMasterElement,
            ),
            const SizedBox(height: 8),
          ],
          Text(
            chart.strengthNote,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            xiYong,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.7,
              color: MjColors.goldBright,
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _ElementBar extends StatelessWidget {
  const _ElementBar({
    required this.element,
    required this.value,
    required this.total,
    required this.highlight,
  });

  final String element;
  final double value;
  final double total;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final pct = (value / total).clamp(0.0, 1.0);
    final hint = pct >= 0.28
        ? '偏旺'
        : pct <= 0.12
            ? '偏弱'
            : '中和';
    final color = _elementColor(element);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                element,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 13,
                  color: highlight ? MjColors.goldBright : MjColors.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                '${value.toStringAsFixed(1)}  ·  ${(pct * 100).toStringAsFixed(0)}%  ·  $hint'
                '${highlight ? '  ·  日主' : ''}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted,
                  fontFeatures: MjFont.tabularNums,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 7,
            backgroundColor: MjColors.goldLine.withValues(alpha: 0.12),
            color: color,
          ),
        ),
      ],
    );
  }
}

class _DaYunTimeline extends StatelessWidget {
  const _DaYunTimeline({
    required this.chart,
    required this.openIndex,
    required this.onToggle,
  });

  final BaziChart chart;
  final int? openIndex;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Column(
        children: [
          for (var i = 0; i < chart.daYunList.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _DaYunTile(
              chart: chart,
              index: i,
              expanded: openIndex == i,
              onTap: () => onToggle(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _DaYunTile extends StatelessWidget {
  const _DaYunTile({
    required this.chart,
    required this.index,
    required this.expanded,
    required this.onTap,
  });

  final BaziChart chart;
  final int index;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = chart.daYunList[index];
    final year0 = chart.birthInfo.year + d.startAge - 1;
    final year1 = chart.birthInfo.year + d.endAge - 1;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: d.isCurrent
              ? MjColors.goldBright.withValues(alpha: 0.12)
              : MjColors.inkBase.withValues(alpha: 0.28),
          border: Border.all(
            color: d.isCurrent
                ? MjColors.goldBright.withValues(alpha: 0.45)
                : MjColors.goldLine.withValues(alpha: 0.18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  d.ganZhi,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    color: d.isCurrent
                        ? MjColors.goldBright
                        : MjColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${d.startAge}–${d.endAge} 岁',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 11,
                    color: MjColors.textMuted,
                  ),
                ),
                const Spacer(),
                if (d.isCurrent)
                  Text(
                    '当前大运',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.goldBright,
                    ),
                  ),
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: MjColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '十神 ${d.tenGod.label}  ·  公历约 $year0–$year1 年',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                color: MjColors.textSecondary,
              ),
            ),
            if (expanded) ...[
              const SizedBox(height: 6),
              Text(
                _daYunHint(d, chart),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  height: 1.7,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '对应流年岁数：虚岁 ${d.startAge} 至 ${d.endAge} 岁'
                '（约公历 $year0–$year1 年）。点开可对照下方流年干支。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  height: 1.65,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _elementColor(String element) => switch (element) {
      '木' => MjColors.jade,
      '火' => MjColors.error,
      '土' => MjColors.amber,
      '金' => MjColors.goldBright,
      _ => MjColors.textSecondary,
    };

String _xiYongHint(String strengthNote) {
  if (strengthNote.contains('偏强')) {
    return '参考建议：你这盘力量偏强，做事宜多分享、输出、流通，别一味硬撑。这是粗略参考，不是铁律。';
  }
  if (strengthNote.contains('偏弱')) {
    return '参考建议：你这盘力量偏弱，宜多休息、多借外力与贵人，别硬扛。这是粗略参考，不是铁律。';
  }
  return '参考建议：你这盘大致平衡，顺着当下节奏微调即可。这是粗略参考，不是铁律。';
}

String _daYunHint(DaYun d, BaziChart chart) {
  final stem = kHeavenlyStems[fixIndex(chart.dayMaster, 10)];
  return '这步大运天干相对日主$stem为「${d.tenGod.label}」。'
      '${_tenGodNote(d.tenGod)}'
      '结合原盘强弱与当年运势，看这十年是偏助你、偏消耗，还是责任压力更明显。';
}

String _tenGodNote(TenGod god) => switch (god) {
      TenGod.biJian || TenGod.jieCai => '比劫（同伴/竞争）：宜合作，也注意别被分走精力或资源。',
      TenGod.shiShen || TenGod.shangGuan => '食伤（表达与产出）：适合把能力做成作品或业绩。',
      TenGod.pianCai || TenGod.zhengCai => '财星主资源、经营与现实回报，宜量入为出、把握节奏。',
      TenGod.qiSha || TenGod.zhengGuan => '官杀（责任与规则）：宜以专业立身，注意节奏与压力。',
      TenGod.pianYin || TenGod.zhengYin => '印星（学习与贵人）：宜进修沉淀，多借文档与人脉。',
    };

/// 把八字盘整理成可复制的纯文本。
String composeBaziChartText(BaziChart c) {
  final birth = c.birthInfo;
  final hourName = (birth.hour >= 0 && birth.hour < kHourNames.length)
      ? kHourNames[birth.hour]
      : '${birth.hour}';
  final stemName = kHeavenlyStems[fixIndex(c.dayMaster, 10)];
  final buf = StringBuffer()
    ..writeln('【四柱八字盘面摘要】')
    ..writeln(
      '出生：公历 ${birth.year}-${birth.month.toString().padLeft(2, '0')}-'
      '${birth.day.toString().padLeft(2, '0')} $hourName'
      ' · ${birth.gender == 'female' ? '女' : '男'}',
    )
    ..writeln('四柱：${c.fourPillars.join('  ')}')
    ..writeln('日主：$stemName（${c.dayMasterElement}）')
    ..writeln(c.strengthNote)
    ..writeln(_xiYongHint(c.strengthNote))
    ..writeln('旬空：${c.kongWang.join('、')}')
    ..writeln();

  for (final p in c.pillars) {
    buf.writeln(
      '${p.label}  ${p.ganZhi}  十神 ${p.tenGod.label}  纳音 ${p.naYin}',
    );
    buf.writeln(
      '  藏干：${[
        for (var i = 0; i < p.hiddenStems.length; i++)
          '${kHeavenlyStems[fixIndex(p.hiddenStems[i], 10)]}'
              '（${p.hiddenTenGods[i].label}）',
      ].join('、')}',
    );
  }

  buf
    ..writeln()
    ..writeln(
      '五行：${[
        for (final e in kElements)
          '$e ${(c.elementCounts[e] ?? 0).toStringAsFixed(1)}',
      ].join('  ')}',
    )
    ..writeln(
      '起运：${c.startAge} 岁${c.startAgeEstimated ? '（估算）' : ''}'
      ' · ${c.forward ? '顺排' : '逆排'}',
    )
    ..writeln('大运：');
  for (final d in c.daYunList) {
    final year0 = birth.year + d.startAge - 1;
    final year1 = birth.year + d.endAge - 1;
    buf.writeln(
      '  ${d.isCurrent ? '▶ ' : '  '}'
      '${d.startAge}–${d.endAge}岁  ${d.ganZhi}  ${d.tenGod.label}'
      '  约 $year0–$year1 年',
    );
  }
  buf.writeln('流年：');
  for (final y in c.liuNianList) {
    buf.writeln(
      '  ${y.isCurrent ? '▶ ' : '  '}'
      '${y.year}  ${y.ganZhi}  ${y.tenGod.label}',
    );
  }
  return buf.toString().trim();
}



/// 五行与喜用卡片：直接回答新手最常问的问题。
class _WuXingXiYongCard extends StatelessWidget {
  const _WuXingXiYongCard({required this.chart, required this.hint});

  final BaziChart chart;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final entries = chart.elementCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return MjPaperCard(
      key: const ValueKey('bazi-wuxing-xiyong-card'),
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '五行强弱 · 怎么用',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '粗略参考 · 不是铁律',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              for (final e in kElements)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        e,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (chart.elementCounts[e] ?? 0).toStringAsFixed(1),
                        style: TextStyle(
                          fontFamily: MjFont.mono,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: MjColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            '气最旺：${entries.isEmpty ? '—' : entries.first.key} · 相对偏弱：${entries.isEmpty ? '—' : entries.last.key}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hint,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.55,
              color: MjColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
