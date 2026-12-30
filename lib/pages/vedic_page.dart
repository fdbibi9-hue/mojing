/// 吠陀占星（Jyotish）：恒星黄道 + 整宫 + 二十七宿 + Vimshottari 大运。
///
/// 三处与西洋盘不同，界面上必须写清楚，否则用户会拿两套盘对照着吵：
/// - 黄道：恒星（减 Lahiri 岁差），不是回归黄道；
/// - 宫位：整宫制，上升所在整宫即第 1 宫；
/// - 运期：由月亮所在宿决定大运起点。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/iztro/constants.dart' show kHourNames;
import '../engine/types.dart';
import '../engine/vedic/vedic_engine.dart';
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
import '../widgets/pan_board.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';
import '../engine/local_conclusion.dart';
import '../widgets/local_conclusion_card.dart';
import '../widgets/chart_guide.dart';

class VedicPage extends StatefulWidget {
  const VedicPage({super.key, this.initial, this.autoCast = false});

  final BirthInfo? initial;
  final bool autoCast;

  @override
  State<VedicPage> createState() => _VedicPageState();
}

class _VedicPageState extends State<VedicPage> {
  final AiApi _ai = const AiApi();
  VedicChart? _chart;

  /// 解读档位（本地 / 快速 / 完整）
  InterpretMode _mode = InterpretMode.quick;

  String? _error;
  bool _busy = false;
  final InterpretCache _interp = InterpretCache();
  int? _openDasha;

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

  static const List<String> _vedicSuggestions = [
    '上升星座与命主星格局如何？请结合落宫说明',
    '当前 Dasha 大运重点与转折是什么？',
    '月亮星宿与情感心理有哪些特质？',
    '事业财富宫位给我哪些指引？',
  ];

  static const Map<String, List<String>> _vedicCategories = {
    '上升命主': [
      '上升星座与命主星格局如何？请结合落宫说明',
      '命主星的庙旺落陷对性格与行动力有何影响？',
    ],
    'Dasha 运期': [
      '当前 Dasha 大运重点与转折是什么？',
      '当前小运与下一运交接前后要注意什么？',
    ],
    '月亮星宿': [
      '月亮星宿与情感心理有哪些特质？',
      '月亮所落宫位如何影响安全感与亲密关系？',
    ],
    '事业财富': [
      '事业财富宫位给我哪些指引？',
      '第十宫与第二、十一宫如何配合看事业积累？',
    ],
  };

  static const List<String> _vedicExtra = [
    '健康与作息方面需要注意什么？',
    '婚姻第七宫有哪些相处提示？',
    '今年适合进取还是守成？',
    '把上面的建议整理成具体行动清单',
  ];

  /// 出生地经纬度。缺省成都——与主要用户分布一致，但界面明确提示可改。
  double _lat = 30.67;
  double _lon = 104.07;

  void _cast(BirthInfo birth) {
    setState(() {
      _busy = true;
      _error = null;
      _interp.clear();
      _openDasha = null;
    });
    try {
      final chart = VedicEngine.build(
        birth,
        now: DateTime.now(),
        latitude: _lat,
        longitude: _lon,
      );
      AppScope.read(context).rememberBirth(birth, kind: 'vedic');
      setState(() {
        _chart = chart;
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = '排盘失败：$e';
        _busy = false;
      });
    }
  }

  Future<void> _interpret({InterpretMode? mode}) async {
    final chart = _chart;
    if (chart == null) return;
    final m = mode ?? _mode;
    final state = AppScope.read(context);
    if (m == InterpretMode.local) {
      final localText = _localTemplate(chart);
      setState(() => _interp.setSuccess(m, localText));
      AiHistoryStore.add(
        method: 'vedic',
        title: '吠陀占星',
        mode: 'local',
        text: localText,
        scope: state.user?.id ?? 'guest',
      );
      return;
    }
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
      final res = await _ai.interpretVedic(
        token: state.token!,
        chart: {
          ...chart.toJson(),
          // 【当前运期】是硬要求：网页版曾漏掉这段被用户指出
          'currentDashaLine': chart.currentDashaLine,
        },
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
          method: 'vedic',
          title: '吠陀占星',
          mode: m.key,
          text: res.text,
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
  String _localTemplate(VedicChart c) => vedicLocalText(c);

  Future<void> _copyChart(VedicChart c) async {
    AppScope.read(context).triggerHaptic();
    await Clipboard.setData(ClipboardData(text: composeVedicChartText(c)));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制吠陀盘面摘要',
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
    return MjPageShell(
      title: '吠陀占星',
      subtitle: _chart == null ? '恒星黄道 · 整宫制' : '二十七宿 · Vimshottari',
      actions: [
        if (_chart != null)
          TextButton(
            onPressed: () => setState(() {
              _chart = null;
              _interp.clear();
              _openDasha = null;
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
          else if (_chart == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MethodIntroCard(methodId: 'vedic', name: '吠陀占星', subtitle: '恒星黄道 · 整宫制 · 二十七宿'),
                _latLon(),
                const SizedBox(height: MjGrid.s4),
                BirthForm(initial: widget.initial ?? AppScope.read(context).lastBirth, onSubmit: _cast),
              ],
            )
          else
            _result(_chart!),
        ],
      ),
    );
  }

  Widget _latLon() {
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '出生地（决定上升与宫位）',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              letterSpacing: 1.2,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Expanded(
                child: _Num(
                  label: '纬度',
                  value: _lat,
                  min: -60,
                  max: 60,
                  onChanged: (v) => setState(() => _lat = v),
                ),
              ),
              const SizedBox(width: MjGrid.s4),
              Expanded(
                child: _Num(
                  label: '经度',
                  value: _lon,
                  min: -180,
                  max: 180,
                  onChanged: (v) => setState(() => _lon = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '默认 ${_lat.toStringAsFixed(2)}, ${_lon.toStringAsFixed(2)}（成都）。'
            '上升点每 4 分钟差 1°，经度错 1° 大约差 4 分钟。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10,
              height: 1.6,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _result(VedicChart c) {
    final state = AppScope.read(context);
    final aiText = _interp.textFor(_mode);
    final aiError = _interp.errorFor(_mode);
    final aiBusy = _interp.isBusy(_mode);
    final nakName = kNakshatras[c.moonNakshatra].$1;
    final conclusion = concludeVedic(
      lagnaName: c.lagnaName,
      moonNakshatraName: nakName,
      moonPada: c.moonPada,
      currentDashaLine: c.currentDashaLine,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocalConclusionCard(
          conclusion: conclusion,
          onStartGuide: () => showChartGuide(
            context,
            title: '带我看懂这张吠陀盘',
            steps: [
              ChartGuideStep(
                title: '先看上升',
                body: '上升在 ${c.lagnaName}，代表你对外展现的气质与做事方式。',
              ),
              ChartGuideStep(
                title: '再看月亮与月宿',
                body: '月亮落在 $nakName 第 ${c.moonPada} 足，多关内心感受与习惯节奏。',
              ),
              ChartGuideStep(
                title: '对照当前运期',
                body: '当前大运：${c.currentDashaLine.isEmpty ? '见下方列表' : c.currentDashaLine}。底色看本盘，节奏看运期。',
              ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        MjBoardTitle(
          caption: 'JYOTISH · 吠陀占星',
          title: '上升 ${c.lagnaName} ${c.lagnaDegree.toStringAsFixed(2)}°',
          subtitle: '月宿 ${kNakshatras[c.moonNakshatra].$1}'
              '（${kNakshatras[c.moonNakshatra].$2}）· 第 ${c.moonPada} 足',
        ),
        const SizedBox(height: MjGrid.s3),
        Align(
          alignment: Alignment.centerRight,
          child: MjCopyCapsule(
            key: const ValueKey('vedic-copy-chart'),
            label: '复制吠陀盘',
            onTap: () => _copyChart(c),
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        _VedicOverviewCard(chart: c),
        const SizedBox(height: MjGrid.s3),
        MjBoard(
          children: [
            MjBoardBlock(
              title: '当前运期',
              child: _DashaProgressBlock(chart: c),
            ),
            MjBoardBlock(
              title: '九曜落宫',
              child: MjBoardTable(
                head: const ['曜', '宫', '星座 · 度', '宿 · 足', '状态'],
                rows: [
                  for (final g in c.grahas)
                    [
                      g.name,
                      '${g.house} 宫',
                      '${g.rashiName} ${g.degreeInRashi.toStringAsFixed(1)}°',
                      '${kNakshatras[g.nakshatraIndex].$2}·${g.pada}',
                      [
                        if (g.dignity != null) g.dignity!,
                        if (g.isRetrograde) '逆行',
                        if (g.dignity == null && !g.isRetrograde) '—',
                      ].join(' '),
                    ],
                ],
              ),
            ),
            MjBoardBlock(
              title: 'Vimshottari 大运',
              child: _DashaTimeline(
                chart: c,
                openIndex: _openDasha,
                onToggle: (i) {
                  AppScope.read(context).triggerHaptic();
                  setState(() => _openDasha = _openDasha == i ? null : i);
                },
              ),
            ),
            MjBoardBlock(
              title: '口径',
              child: MjBoardText(
                lines: [
                  '恒星黄道（Lahiri 岁差 ${c.ayanamsa.toStringAsFixed(3)}°）、整宫制。'
                  '星历为自包含低精度实现（太阳/月亮 <0.1°，外行星 <0.5°），'
                  '够定宫位与宿度，不足以做精确合相择时。',
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s4),
        ChartCrossNavBar(
          switchContext: ChartSwitchContext(
            currentMethodId: 'vedic',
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
          methodId: 'vedic',
          fullHint: '吠陀占星暂未收录完整口径资料',
          error: aiError,
          loggedIn: state.isLoggedIn,
          onLogin: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AuthPage()),
          ),
          busy: aiBusy,
          progress: _interp.progressFor(_mode),
          progressLabel: '吠陀占星 · AI 解读生成中',
          text: aiText,
          resultTitle: '吠陀占星 · ${_mode.label}',
          onStart: () => _interpret(),
          followUp: (!aiBusy &&
                  aiText != null &&
                  aiText.trim().isNotEmpty &&
                  _mode != InterpretMode.local &&
                  _chart != null)
              ? FollowUpPanel(
                  key: ValueKey('vedic-followup-${_mode.key}-${aiText.hashCode}'),
                  suggestions: _vedicSuggestions,
                  suggestionCategories: _vedicCategories,
                  extraSuggestions: _vedicExtra,
                  hintText: '针对这张吠陀星盘继续追问…',
                  baseMessages: [
                    {'role': 'user', 'content': '请解读这张吠陀星盘（${_mode.label}）'},
                    {'role': 'assistant', 'content': aiText},
                  ],
                  onAsk: (question, history, {required requestId, onProgress}) {
                    final st = AppScope.read(context);
                    final chart = _chart!;
                    return _ai.interpretVedic(
                      token: st.token ?? '',
                      chart: {
                        ...chart.toJson(),
                        'currentDashaLine': chart.currentDashaLine,
                      },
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
                      method: 'vedic',
                      title: '吠陀占星 · 追问',
                      mode: _mode.key,
                      text: '问：$q\n\n$ans',
                      model: modelId,
                      scope: AppScope.read(context).user?.id ?? 'guest',
                    );
                  },
                )
              : null,
        ),
        const SizedBox(height: MjGrid.s8),
      ],
    );
  }
}

class _Num extends StatelessWidget {
  const _Num({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label ${value.toStringAsFixed(2)}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            color: MjColors.textMuted,
            fontFeatures: MjFont.tabularNums,
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: MjColors.goldBright,
            inactiveTrackColor: MjColors.goldLine.withValues(alpha: 0.2),
            thumbColor: MjColors.goldBright,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// 上升星座对应的命主星（整宫制传统对应）。
const List<String> kLagnaLords = [
  '火', // 白羊
  '金', // 金牛
  '水', // 双子
  '月', // 巨蟹
  '日', // 狮子
  '水', // 处女
  '金', // 天秤
  '火', // 天蝎
  '木', // 人马
  '土', // 摩羯
  '土', // 水瓶
  '木', // 双鱼
];

class _VedicOverviewCard extends StatelessWidget {
  const _VedicOverviewCard({required this.chart});

  final VedicChart chart;

  @override
  Widget build(BuildContext context) {
    final moon = chart.grahas.where((g) => g.name == '月');
    final moonHouse = moon.isEmpty ? null : moon.first.house;
    final lord = kLagnaLords[chart.lagnaRashi];
    GrahaPosition? lordPos;
    for (final g in chart.grahas) {
      if (g.name == lord) {
        lordPos = g;
        break;
      }
    }

    return Container(
      key: const ValueKey('vedic-overview-card'),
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
            '行星落座与运势速览',
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 14,
              letterSpacing: 1.2,
              color: MjColors.goldLine,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          _OverviewLine(
            label: '上升 Lagna',
            value:
                '${chart.lagnaName} ${chart.lagnaDegree.toStringAsFixed(2)}°'
                ' · 命主星 $lord'
                '${lordPos == null ? '' : ' 落 ${lordPos.house} 宫 ${lordPos.rashiName}'}',
          ),
          _OverviewLine(
            label: '月亮星宿',
            value:
                '${kNakshatras[chart.moonNakshatra].$1}'
                '（${kNakshatras[chart.moonNakshatra].$2}）'
                ' · 第 ${chart.moonPada} 足'
                '${moonHouse == null ? '' : ' · 月落 $moonHouse 宫'}',
          ),
          const SizedBox(height: 8),
          Text(
            '九曜摘要',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in chart.grahas)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.pill),
                    color: g.isRetrograde
                        ? MjColors.amber.withValues(alpha: 0.10)
                        : MjColors.goldBright.withValues(alpha: 0.04),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.26),
                    ),
                  ),
                  child: Text(
                    '${g.name} ${g.rashiName}${g.house}宫'
                    '${g.isRetrograde ? ' · 逆行' : ''}'
                    '${g.dignity == null ? '' : ' · ${g.dignity}'}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textSecondary,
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

class _OverviewLine extends StatelessWidget {
  const _OverviewLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.55,
              color: MjColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashaProgressBlock extends StatelessWidget {
  const _DashaProgressBlock({required this.chart});

  final VedicChart chart;

  @override
  Widget build(BuildContext context) {
    final idx = chart.currentMahadashaIndex;
    final md = (idx >= 0 && idx < chart.mahadashas.length)
        ? chart.mahadashas[idx]
        : null;
    final now = DateTime.now();
    var progress = 0.0;
    if (md != null) {
      final total = md.end.difference(md.start).inMinutes;
      final done = now.difference(md.start).inMinutes;
      if (total > 0) progress = (done / total).clamp(0.0, 1.0);
    }
    Antardasha? ad;
    if (md != null &&
        chart.currentAntardashaIndex >= 0 &&
        chart.currentAntardashaIndex < md.antardashas.length) {
      ad = md.antardashas[chart.currentAntardashaIndex];
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            chart.currentDashaLine,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          if (md != null) ...[
            const SizedBox(height: 8),
            Text(
              '当前主运 ${md.lordName}  ·  ${_ymd(md.start)} 至 ${_ymd(md.end)}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: MjColors.goldLine.withValues(alpha: 0.12),
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '主运进度 ${(progress * 100).toStringAsFixed(0)}%'
              '${ad == null ? '' : '  ·  当前小运 ${ad.lordName}（${_ymd(ad.start)} 至 ${_ymd(ad.end)}）'}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DashaTimeline extends StatelessWidget {
  const _DashaTimeline({
    required this.chart,
    required this.openIndex,
    required this.onToggle,
  });

  final VedicChart chart;
  final int? openIndex;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Column(
        children: [
          for (var i = 0; i < chart.mahadashas.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _DashaTile(
              dasha: chart.mahadashas[i],
              expanded: openIndex == i,
              onTap: () => onToggle(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _DashaTile extends StatelessWidget {
  const _DashaTile({
    required this.dasha,
    required this.expanded,
    required this.onTap,
  });

  final Mahadasha dasha;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: dasha.isCurrent
              ? MjColors.goldBright.withValues(alpha: 0.12)
              : MjColors.inkBase.withValues(alpha: 0.28),
          border: Border.all(
            color: dasha.isCurrent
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
                  '${dasha.lordName}大运',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: dasha.isCurrent
                        ? MjColors.goldBright
                        : MjColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_ymd(dasha.start)} 至 ${_ymd(dasha.end)}',
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
                if (dasha.isCurrent)
                  Text(
                    '当前主运',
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
            if (expanded) ...[
              const SizedBox(height: 6),
              for (final ad in dasha.antardashas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '${ad.isCurrent ? '▶ ' : '  '}'
                    '${ad.lordName}小运  ${_ymd(ad.start)} 至 ${_ymd(ad.end)}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: ad.isCurrent
                          ? MjColors.goldBright
                          : MjColors.textSecondary,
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

String _ymd(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// 把吠陀盘整理成可复制的纯文本。
String composeVedicChartText(VedicChart c) {
  final birth = c.birthInfo;
  final hourName = (birth.hour >= 0 && birth.hour < kHourNames.length)
      ? kHourNames[birth.hour]
      : '${birth.hour}';
  final lord = kLagnaLords[c.lagnaRashi];
  final buf = StringBuffer()
    ..writeln('【吠陀占星盘面摘要】')
    ..writeln(
      '出生：公历 ${birth.year}-${birth.month.toString().padLeft(2, '0')}-'
      '${birth.day.toString().padLeft(2, '0')} $hourName'
      ' · ${birth.gender == 'female' ? '女' : '男'}',
    )
    ..writeln(
      '上升：${c.lagnaName} ${c.lagnaDegree.toStringAsFixed(2)}°  命主星 $lord',
    )
    ..writeln(
      '月亮星宿：${kNakshatras[c.moonNakshatra].$1}'
      '（${kNakshatras[c.moonNakshatra].$2}）第 ${c.moonPada} 足',
    )
    ..writeln('岁差 Lahiri：${c.ayanamsa.toStringAsFixed(3)}°')
    ..writeln(c.currentDashaLine)
    ..writeln()
    ..writeln('九曜：');
  for (final g in c.grahas) {
    buf.writeln(
      '  ${g.name}  ${g.house}宫  ${g.rashiName} ${g.degreeInRashi.toStringAsFixed(2)}°'
      '  ${kNakshatras[g.nakshatraIndex].$2}·${g.pada}'
      '${g.dignity == null ? '' : '  ${g.dignity}'}'
      '${g.isRetrograde ? '  逆行' : ''}',
    );
  }
  buf.writeln();
  buf.writeln('Vimshottari 大运：');
  for (final m in c.mahadashas) {
    buf.writeln(
      '  ${m.isCurrent ? '▶ ' : '  '}'
      '${m.lordName}  ${_ymd(m.start)} 至 ${_ymd(m.end)}'
      '  ${m.years.toStringAsFixed(1)} 年',
    );
    if (m.isCurrent) {
      for (final ad in m.antardashas) {
        buf.writeln(
          '      ${ad.isCurrent ? '▶ ' : '  '}'
          '${ad.lordName}小运  ${_ymd(ad.start)} 至 ${_ymd(ad.end)}',
        );
      }
    }
  }
  return buf.toString().trim();
}
