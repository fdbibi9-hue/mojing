/// /heming — 紫微合盘（网页端 1:1 对齐）。
///
/// 结构：快捷填入（历史资料回填甲/乙）→ 双方 BirthForm → 各自起盘 →
/// 双方盘面摘要 → 「开始合盘分析」调 /api/heming → 分析结果 + 追问。
/// 分析与追问都带 assistant 历史，上下文连续。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/iztro/mutagen.dart';
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../data/local_templates.dart';
import '../state/app_state.dart';
import '../state/remote_config.dart';
import '../state/stores.dart';
import '../widgets/method_intro.dart';
import 'chart_cross_nav.dart';
import '../widgets/forms.dart';
import '../widgets/interpret_mode_bar.dart';
import '../widgets/interpret_result.dart';
import '../engine/local_conclusion.dart';
import '../widgets/local_conclusion_card.dart';
import '../widgets/followup_panel.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import '../state/copy_text.dart';

const Map<String, String> _starElem = {
  '紫微': '土',
  '天机': '木',
  '太阳': '火',
  '武曲': '金',
  '天同': '水',
  '廉贞': '火',
  '天府': '土',
  '太阴': '水',
  '贪狼': '木',
  '巨门': '水',
  '天相': '水',
  '天梁': '土',
  '七杀': '金',
  '破军': '水',
};

const Map<String, String> _elemSheng = {
  '木': '火',
  '火': '土',
  '土': '金',
  '金': '水',
  '水': '木',
};

const Map<String, String> _elemKe = {
  '木': '土',
  '土': '水',
  '水': '火',
  '火': '金',
  '金': '木',
};

Palace? _palaceNamed(ZiweiChart chart, String name) {
  for (final p in chart.palaces) {
    if (p.name == name) return p;
  }
  return null;
}

Palace? _mingPalace(ZiweiChart chart) {
  for (final p in chart.palaces) {
    if (p.isMingGong) return p;
  }
  return _palaceNamed(chart, '命宫');
}

String _majorStarsOf(Palace? p) {
  if (p == null) return '—';
  final main = p.stars.where((s) => s.type == 'major').map((s) => s.name).toList();
  if (main.isNotEmpty) return main.join('·');
  if (p.borrowedStars != null && p.borrowedStars!.isNotEmpty) {
    return '空宫借${p.borrowedFromName ?? '对宫'}（${p.borrowedStars!.join('·')}）';
  }
  return '空宫';
}

List<String> _majorStarNames(Palace? p) {
  if (p == null) return const [];
  final main = p.stars.where((s) => s.type == 'major').map((s) => s.name).toList();
  if (main.isNotEmpty) return main;
  return p.borrowedStars ?? const [];
}

List<({String star, SiHua hua, String palace})> _natalSihua(ZiweiChart chart) {
  final table = mutagenOfStem(chart.lunarInfo.yearStem);
  final out = <({String star, SiHua hua, String palace})>[];
  for (final p in chart.palaces) {
    for (final s in p.stars) {
      final hua = s.siHua ?? table[s.name];
      if (hua != null) {
        out.add((star: s.name, hua: hua, palace: p.name));
      }
    }
  }
  out.sort((a, b) => a.hua.index.compareTo(b.hua.index));
  return out;
}

String _sihuaLine(ZiweiChart chart) {
  final items = _natalSihua(chart);
  if (items.isEmpty) return '未取到生年四化';
  return items
      .map((e) => '${e.star}化${e.hua.label}落${e.palace}')
      .join('；');
}

/// 双方盘面契合速览：纯本地计算，即时可见。
({List<String> highlights, List<String> tips, String summary})
    buildHemingFitPreview(ZiweiChart a, ZiweiChart b) {
  final mingA = _mingPalace(a);
  final mingB = _mingPalace(b);
  final fuqiA = _palaceNamed(a, '夫妻');
  final fuqiB = _palaceNamed(b, '夫妻');
  final starsMingA = _majorStarNames(mingA);
  final starsMingB = _majorStarNames(mingB);
  final starsFuqiA = _majorStarNames(fuqiA);
  final starsFuqiB = _majorStarNames(fuqiB);
  final huaA = _natalSihua(a);
  final huaB = _natalSihua(b);

  final highlights = <String>[];
  final tips = <String>[];

  highlights.add(
    '甲方命宫 ${_majorStarsOf(mingA)} · 夫妻宫 ${_majorStarsOf(fuqiA)} · ${a.wuxingJuName}',
  );
  highlights.add(
    '乙方命宫 ${_majorStarsOf(mingB)} · 夫妻宫 ${_majorStarsOf(fuqiB)} · ${b.wuxingJuName}',
  );
  highlights.add('甲方生年四化：${_sihuaLine(a)}');
  highlights.add('乙方生年四化：${_sihuaLine(b)}');

  if (a.wuxingJu == b.wuxingJu) {
    highlights.add('双方同属${a.wuxingJuName}，做事节奏与起限早晚更接近，容易对上时间表。');
  } else {
    tips.add(
      '甲方${a.wuxingJuName}、乙方${b.wuxingJuName}，大限起步与事务节奏可能一快一慢，约定节点时宜把时间说清楚。',
    );
  }

  final elemA = starsMingA.isEmpty ? null : _starElem[starsMingA.first];
  final elemB = starsMingB.isEmpty ? null : _starElem[starsMingB.first];
  if (elemA != null && elemB != null) {
    if (elemA == elemB) {
      highlights.add('双方命宫主星同属$elemA，气场相近，沟通成本通常更低。');
    } else if (_elemSheng[elemA] == elemB) {
      highlights.add('甲方命宫$elemA生乙方命宫$elemB，甲方更容易成为推动与托底的一方。');
    } else if (_elemSheng[elemB] == elemA) {
      highlights.add('乙方命宫$elemB生甲方命宫$elemA，乙方更容易成为推动与托底的一方。');
    } else if (_elemKe[elemA] == elemB || _elemKe[elemB] == elemA) {
      tips.add('双方命宫五行有相克倾向，意见不合时容易各执一端，宜先对齐目标再谈对错。');
    } else {
      highlights.add('双方命宫五行既非同气也非对克，互动空间较大，关键看夫妻宫是否接得住。');
    }
  }

  final aFuqiInBMing = starsFuqiA.where(starsMingB.contains).toList();
  final bFuqiInAMing = starsFuqiB.where(starsMingA.contains).toList();
  if (aFuqiInBMing.isNotEmpty) {
    highlights.add('甲方夫妻宫主星 ${aFuqiInBMing.join('·')} 出现在乙方命宫，乙方气质容易被甲方当成「对的人」。');
  }
  if (bFuqiInAMing.isNotEmpty) {
    highlights.add('乙方夫妻宫主星 ${bFuqiInAMing.join('·')} 出现在甲方命宫，甲方气质容易被乙方当成「对的人」。');
  }
  if (aFuqiInBMing.isEmpty && bFuqiInAMing.isEmpty) {
    tips.add('双方夫妻宫主星与对方命宫主星没有直接重合，吸引力更多来自相处磨合，不宜只凭第一印象定调。');
  }

  void scanHua(
    String who,
    List<({String star, SiHua hua, String palace})> hua,
  ) {
    for (final e in hua) {
      if (e.hua == SiHua.lu &&
          (e.palace == '命宫' || e.palace == '夫妻' || e.palace == '福德')) {
        highlights.add('$who ${e.star}化禄落${e.palace}，关系里较容易给出实际好处与情绪补给。');
      }
      if (e.hua == SiHua.ji && (e.palace == '夫妻' || e.palace == '命宫')) {
        tips.add('$who ${e.star}化忌落${e.palace}，亲密关系里容易反复同一课题，宜把期待说具体。');
      }
      if (e.hua == SiHua.quan && e.palace == '夫妻') {
        tips.add('$who ${e.star}化权落夫妻宫，相处中主导欲较强，适合分工明确而忌互相压过对方。');
      }
    }
  }

  scanHua('甲方', huaA);
  scanHua('乙方', huaB);

  if (highlights.length <= 4) {
    highlights.add('双方盘面已经对齐，可先看命宫与夫妻宫主星是否互补，再决定要不要做完整合盘。');
  }
  if (tips.isEmpty) {
    tips.add('目前没有特别刺眼的冲克标记，长期相处仍要把财务边界与沟通节奏提前讲清。');
  }

  final summary = StringBuffer()
    ..writeln('【紫微合盘 · 双方盘面契合速览】')
    ..writeln('甲方：${a.birthInfo.name ?? '未填姓名'} · ${a.wuxingJuName}')
    ..writeln('  命宫 ${_majorStarsOf(mingA)} · 夫妻宫 ${_majorStarsOf(fuqiA)}')
    ..writeln('  生年四化：${_sihuaLine(a)}')
    ..writeln('乙方：${b.birthInfo.name ?? '未填姓名'} · ${b.wuxingJuName}')
    ..writeln('  命宫 ${_majorStarsOf(mingB)} · 夫妻宫 ${_majorStarsOf(fuqiB)}')
    ..writeln('  生年四化：${_sihuaLine(b)}')
    ..writeln()
    ..writeln('互动亮点：');
  for (final h in highlights) {
    summary.writeln('· $h');
  }
  summary.writeln();
  summary.writeln('相处提示：');
  for (final t in tips) {
    summary.writeln('· $t');
  }
  summary.writeln();
  summary.writeln('本卡为本地即时对照，不耗积分；完整关系判断仍以合盘解读为准。');

  return (highlights: highlights, tips: tips, summary: summary.toString().trim());
}

class HemingPage extends StatefulWidget {
  const HemingPage({super.key});

  @override
  State<HemingPage> createState() => _HemingPageState();
}

class _HemingPageState extends State<HemingPage> {
  BirthInfo? _birthA;
  BirthInfo? _birthB;
  ZiweiChart? _chartA;
  ZiweiChart? _chartB;
  BirthInfo? _prefillA;
  BirthInfo? _prefillB;
  int _prefillKey = 0;

  final InterpretCache _interp = InterpretCache();

  /// 解读档位（本地 / 快速 / 完整）
  InterpretMode _mode = InterpretMode.quick;

  @override
  void dispose() {
    super.dispose();
  }

  void _castSide(BirthInfo birth, bool sideA) async {
    final state = AppScope.read(context);
    try {
      final chart = generateChart(
        birth,
        lunar: state.lunar,
        now: DateTime.now(),
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      setState(() {
        if (sideA) {
          _birthA = birth;
          _chartA = chart;
        } else {
          _birthB = birth;
          _chartB = chart;
        }
        _interp.clear();
      });
      await state.rememberBirth(birth, kind: 'heming');
      // 双方都起出盘 = 合盘有结果，综合页其余四项随之解锁
      if (_chartA != null && _chartB != null) {
        await state.markSynastryDone();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('起盘失败：$e')),
      );
    }
  }

  Future<void> _runAnalysis() async {
    final state = AppScope.read(context);
    final chartA = _chartA;
    final chartB = _chartB;
    final m = _mode;
    if (chartA == null || chartB == null) {
      setState(() => _interp.setError(m, '请先填写并起盘双方出生信息'));
      return;
    }
    if (m == InterpretMode.local) {
      final localText = _localTemplate();
      setState(() => _interp.setSuccess(m, localText));
      AiHistoryStore.add(
        method: 'heming',
        title: '紫微合盘',
        mode: 'local',
        text: localText,
        scope: state.user?.id ?? 'guest',
      );
      return;
    }
    setState(() {
      _interp.setBusy(m, true);
      _interp.setError(m, null);
    });
    final reqId = _interp.requestIdFor(m, newRequestId);
    var ok = false;
    try {
      final res = await const AiApi().heming(
        token: state.token ?? '',
        chartA: _chartJson(chartA),
        chartB: _chartJson(chartB),
        mode: m,
        requestId: reqId,
        onProgress: (p) {
          if (mounted &&
              _interp.isBusy(m) &&
              _chartA == chartA &&
              _chartB == chartB) {
            setState(() => _interp.setProgress(m, p));
          }
        },
      );
      if (!mounted || _chartA != chartA || _chartB != chartB) return;
      ok = res.error == null;
      setState(() {
        if (res.error != null) {
          _interp.setError(m, res.error);
        } else {
          _interp.setSuccess(m, res.text);
        }
      });
      if (res.error == null) {
        AiHistoryStore.add(
          method: 'heming',
          title: '紫微合盘',
          mode: m.key,
          text: res.text,
          scope: state.user?.id ?? 'guest',
        );
      }
    } catch (e) {
      if (mounted && _chartA == chartA && _chartB == chartB) {
        setState(() => _interp.setError(m, friendlyAiError(e, fallback: '合盘暂时未完成，请稍后再试。')));
      }
    } finally {
      if (mounted) {
        setState(() => _interp.finish(m, reqId, success: ok));
      }
    }
  }

  /// 服务端 `validChart` 要 `birthInfo`（年/月/日/时为整数），而 ZiweiChart.toJson()
  /// 本身不带——这里补上，否则合盘接口回「需要双方完整命盘」。
  Map<String, dynamic> _chartJson(ZiweiChart c) => {
        ...c.toJson(),
        'birthInfo': {
          'year': c.birthInfo.year,
          'month': c.birthInfo.month,
          'day': c.birthInfo.day,
          'hour': c.birthInfo.hour,
          'gender': c.birthInfo.gender,
          if (c.birthInfo.longitude != null) 'longitude': c.birthInfo.longitude,
        },
      };

  /// 本地模板（离线，不耗积分）：两张命盘各出一份长文模板（≥1000 字）。
  String _localTemplate() {
    final a = ziweiLocalText(_chartA!, title: '紫微合盘 · 甲方');
    final b = ziweiLocalText(_chartB!, title: '紫微合盘 · 乙方');
    return '【本地模板 · 紫微合盘】\n\n$a\n\n$b';
  }

  void _haptic() => AppScope.read(context).triggerHaptic();

  void _swapSides() {
    _haptic();
    setState(() {
      final birthA = _birthA;
      final birthB = _birthB;
      final chartA = _chartA;
      final chartB = _chartB;
      final prefillA = _prefillA;
      final prefillB = _prefillB;
      _birthA = birthB;
      _birthB = birthA;
      _chartA = chartB;
      _chartB = chartA;
      _prefillA = prefillB ?? birthB;
      _prefillB = prefillA ?? birthA;
      _prefillKey++;
      _interp.clear();
    });
  }

  Future<void> _copyHemingSummary() async {
    final a = _chartA;
    final b = _chartB;
    if (a == null || b == null) return;
    _haptic();
    final fit = buildHemingFitPreview(a, b);
    await copyToClipboard(fit.summary);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制合盘摘要',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// 切换解读档位：只切换展示，已有结果直接显示；绝不自动发起解读。
  void _switchMode(InterpretMode m) {
    if (_mode == m) return;
    setState(() => _mode = m);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    final history = state.history;
    final analysis = _interp.textFor(_mode) ?? '';
    final analysisError = _interp.errorFor(_mode);
    final analyzing = _interp.isBusy(_mode);

    return MjPageShell(
      title: '紫微合盘',
      subtitle: '合盘 · 双盘对读 · 一处照见',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MethodIntroCard(methodId: 'heming', name: '紫微合盘', subtitle: '双盘对读 · 夫妻宫 / 福德宫 / 四化'),
          Text(
            '把两张命盘叠在一起，看夫妻宫、福德宫与四化如何互相触发。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.7,
                color: MjColors.textSecondary),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 快捷填入 ──
          if (history.isNotEmpty) ...[
            Text('快捷填入 · 点一下回填甲方或乙方',
                style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textMuted)),
            const SizedBox(height: MjGrid.s2),
            Wrap(
              spacing: MjGrid.s2,
              runSpacing: MjGrid.s2,
              children: [
                for (final b in history.take(5))
                  GestureDetector(
                    onTap: () => setState(() {
                      _prefillA = b;
                      _prefillKey++;
                    }),
                    child: _prefillChip(b, '甲'),
                  ),
              ],
            ),
            const SizedBox(height: MjGrid.s2),
            Wrap(
              spacing: MjGrid.s2,
              runSpacing: MjGrid.s2,
              children: [
                for (final b in history.take(5))
                  GestureDetector(
                    onTap: () => setState(() {
                      _prefillB = b;
                      _prefillKey++;
                    }),
                    child: _prefillChip(b, '乙'),
                  ),
              ],
            ),
            const SizedBox(height: MjGrid.s4),
          ],

          // ── 双方表单 ──
          _sideCard('甲方', _prefillA, _birthA, _chartA,
              (b) => _castSide(b, true)),
          const SizedBox(height: MjGrid.s3),
          Align(
            alignment: Alignment.center,
            child: MjPillButton(
              label: '互换甲乙双方',
              filled: false,
              onPressed: (_birthA != null ||
                      _birthB != null ||
                      _prefillA != null ||
                      _prefillB != null ||
                      _chartA != null ||
                      _chartB != null)
                  ? _swapSides
                  : null,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          _sideCard('乙方', _prefillB, _birthB, _chartB,
              (b) => _castSide(b, false)),

          if (_chartA != null && _chartB != null) ...[
            const SizedBox(height: MjGrid.s5),
            _fitPreviewCard(_chartA!, _chartB!),
          ],

          const SizedBox(height: MjGrid.s5),

          ChartCrossNavBar(
            switchContext: ChartSwitchContext(
              currentMethodId: 'heming',
              birth: _birthA ?? _chartA?.birthInfo,
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 合盘分析 ──
          InterpretModeBar(
            mode: _mode,
            onChanged: (m) => _switchMode(m),
            system: 'heming',
            rewards: state.rewards,
            fullEnabled: true,
            methodId: 'heming',
          ),
          const SizedBox(height: MjGrid.s3),
          MjPillButton(
            label: analyzing
                ? '合盘分析中…'
                : (_mode == InterpretMode.full &&
                        !RemoteConfigService.instance.config.fullInterpret.isAvailable('heming'))
                    ? RemoteConfigService.instance.config.fullInterpret.disabledLabel
                    : interpretStartButtonLabel(
                        _mode,
                        retry: analysisError != null,
                        costLabel: interpretCostLabel('heming', _mode, state.rewards),
                      ),
            onPressed:
                (_chartA != null &&
                        _chartB != null &&
                        !analyzing &&
                        !(_mode == InterpretMode.full &&
                            !RemoteConfigService.instance.config.fullInterpret.isAvailable('heming')))
                    ? () => _runAnalysis()
                    : null,
            expand: true,
          ),
          if (_chartA == null || _chartB == null) ...[
            const SizedBox(height: MjGrid.s2),
            Center(
              child: Text(
                '双方都起盘后才能合盘',
                style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.textMuted),
              ),
            ),
          ],

          if (analysisError != null) ...[
            const SizedBox(height: MjGrid.s3),
            MjNotice(text: analysisError, tone: MjNoticeTone.error),
          ],
          if (analyzing) ...[
            const SizedBox(height: MjGrid.s4),
            InterpretProgressCard(
              progress: _interp.progressFor(_mode),
              mode: _mode,
              label: '紫微合盘 · AI 解读生成中',
            ),
          ],
          if (analysis.isNotEmpty) ...[
            const SizedBox(height: MjGrid.s4),
            InterpretResultCard(
              title: '紫微合盘 · ${_mode.label}',
              text: analysis,
            ),
            const SizedBox(height: MjGrid.s3),
            // 追问面板（多轮上下文，首解原文保持不变）
            if (_mode != InterpretMode.local && _chartA != null && _chartB != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FollowUpPanel(
                  key: ValueKey('heming-followup-${_mode.key}-${analysis.hashCode}'),
                  title: '合盘继续追问',
                  subtitle: '针对双方相处与这份合盘结论接着提问',
                  suggestions: const [
                    '双方性格互补与核心摩擦点',
                    '感情长期发展与婚姻节奏',
                    '财务与事业合作是否合适',
                    '如何改善彼此沟通方式',
                  ],
                  baseMessages: [
                    {'role': 'user', 'content': '请对这两张命盘做完整的合盘分析（${_mode.label}）'},
                    {'role': 'assistant', 'content': analysis},
                  ],
                  onAsk: (question, history, {required requestId, onProgress}) {
                    final st = AppScope.read(context);
                    final ca = _chartA, cb = _chartB;
                    if (ca == null || cb == null) {
                      return Future.value(const InterpretResult(text: '', error: '请先起盘双方命盘'));
                    }
                    return const AiApi().heming(
                      token: st.token ?? '',
                      chartA: _chartJson(ca),
                      chartB: _chartJson(cb),
                      question: question,
                      mode: _mode,
                      model: st.selectedModelId?.toString(),
                      requestId: requestId,
                      history: history,
                      followUp: true,
                      onProgress: onProgress,
                    );
                  },
                  onTurnCompleted: (q, ans, modelId) {
                    AiHistoryStore.add(
                      method: 'heming',
                      title: '紫微合盘 · 追问',
                      mode: _mode.key,
                      text: '问：$q\n\n$ans',
                      model: modelId,
                      scope: AppScope.read(context).user?.id ?? 'guest',
                    );
                  },
                ),
              ),
          ],
          const SizedBox(height: MjGrid.s6),
          Text(
            '合盘分析为传统文化算法演示，不构成任何预测或关系建议。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _prefillChip(BirthInfo b, String side) {
    final label = (b.name != null && b.name!.isNotEmpty)
        ? '${b.name}（${b.year}-${b.month}-${b.day}）'
        : '${b.year}-${b.month}-${b.day}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.25)),
      ),
      child: Text('$side · $label',
          style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              color: MjColors.textSecondary)),
    );
  }

  Widget _sideCard(
    String label,
    BirthInfo? prefill,
    BirthInfo? birth,
    ZiweiChart? chart,
    ValueChanged<BirthInfo> onSubmit,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                letterSpacing: 2,
                color: MjColors.goldBright),
          ),
          const SizedBox(height: MjGrid.s2),
          if (chart != null)
            _chartSummary(label, chart)
          else
            BirthForm(
              key: ValueKey('$label-${prefill?.hashCode ?? 'empty'}-$_prefillKey'),
              initial: prefill,
              submitLabel: '$label 起盘',
              onSubmit: onSubmit,
            ),
        ],
      );

  Widget _fitPreviewCard(ZiweiChart a, ZiweiChart b) {
    final fit = buildHemingFitPreview(a, b);
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LocalConclusionCard(
            conclusion: concludeHeming(
              summaryLine: fit.summary.split('\n').firstWhere(
                    (e) => e.trim().isNotEmpty,
                    orElse: () => '双方命盘已排出，下面是契合速览。',
                  ),
              highlights: fit.highlights,
              tips: fit.tips,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Expanded(
                child: Text(
                  '双方盘面契合速览',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 16,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '本地计算 · 0 积分',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.goldBright,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '提取双方命宫主星、夫妻宫主星、五行局与生年四化落宫，先看结构对照，再决定是否做 AI 合盘。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.65,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          _kv('甲命宫', _majorStarsOf(_mingPalace(a))),
          _kv('乙命宫', _majorStarsOf(_mingPalace(b))),
          _kv('甲夫妻', _majorStarsOf(_palaceNamed(a, '夫妻'))),
          _kv('乙夫妻', _majorStarsOf(_palaceNamed(b, '夫妻'))),
          _kv('甲五行局', a.wuxingJuName),
          _kv('乙五行局', b.wuxingJuName),
          _kv('甲四化', _sihuaLine(a)),
          _kv('乙四化', _sihuaLine(b)),
          const SizedBox(height: MjGrid.s2),
          Text(
            '互动亮点',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 13.5,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(height: 6),
          for (final h in fit.highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '· $h',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  height: 1.65,
                  color: MjColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '相处提示',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 13.5,
              color: MjColors.amber,
            ),
          ),
          const SizedBox(height: 6),
          for (final t in fit.tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '· $t',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  height: 1.65,
                  color: MjColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: MjGrid.s3),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('heming-copy-summary'),
              onPressed: _copyHemingSummary,
              icon: const Icon(Icons.copy_all_rounded, size: 15),
              label: const Text('复制合盘摘要'),
              style: TextButton.styleFrom(
                foregroundColor: MjColors.goldBright,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartSummary(String label, ZiweiChart chart) {
    final fuqi = _palaceNamed(chart, '夫妻');
    final fude = _palaceNamed(chart, '福德');
    final ming = _mingPalace(chart);

    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label 盘面',
              style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.textPrimary)),
          const SizedBox(height: MjGrid.s2),
          _kv('五行局', chart.wuxingJuName),
          _kv('命宫', '${ming?.name ?? '命宫'} · ${_majorStarsOf(ming)} · ${chart.mingZhu ?? '—'}/${chart.shenZhu ?? '—'}'),
          _kv('夫妻宫', _majorStarsOf(fuqi)),
          _kv('福德宫', _majorStarsOf(fude)),
          _kv('生年四化', _sihuaLine(chart)),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => MjKvRow(
        label: k,
        value: v,
        labelWidth: 72,
        valueSize: 12.5,
        valueColor: MjColors.textSecondary,
        bottom: 4,
      );

}
