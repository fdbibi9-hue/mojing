/// /heming — 紫微合盘（网页端 1:1 对齐）。
///
/// 结构：快捷填入（历史资料回填甲/乙）→ 双方 BirthForm → 各自起盘 →
/// 双方盘面摘要 → 「开始合盘分析」调 /api/heming → 分析结果 + 追问。
/// 分析与追问都带 assistant 历史，上下文连续。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../data/local_templates.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/method_intro.dart';
import '../widgets/forms.dart';
import '../widgets/interpret_mode_bar.dart';
import '../widgets/interpret_result.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import '../widgets/states.dart';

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
  final TextEditingController _followUp = TextEditingController();

  @override
  void dispose() {
    _followUp.dispose();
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
      await state.rememberBirth(birth);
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

  Future<void> _runAnalysis({String? question}) async {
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
    final prev = _interp.textFor(m) ?? '';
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
        question: question,
        mode: m,
        requestId: reqId,
        history: question != null && prev.isNotEmpty
            ? [
                {'role': 'assistant', 'content': prev},
              ]
            : null,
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
          _interp.setSuccess(
            m,
            question != null && prev.isNotEmpty
                ? '$prev\n\n—— 追问 ——\n${res.text}'
                : res.text,
          );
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

  /// 切换解读档位：已解读过的档位直接显示缓存，不重复请求/扣费。
  void _switchMode(InterpretMode m) {
    if (_mode == m) return;
    setState(() => _mode = m);
    if (_interp.textFor(m) == null &&
        _interp.errorFor(m) == null &&
        !_interp.isBusy(m)) {
      _runAnalysis();
    }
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
          const SizedBox(height: MjGrid.s4),
          _sideCard('乙方', _prefillB, _birthB, _chartB,
              (b) => _castSide(b, false)),

          const SizedBox(height: MjGrid.s5),

          // ── 合盘分析 ──
          InterpretModeBar(
            mode: _mode,
            onChanged: (m) => _switchMode(m),
            system: 'heming',
            rewards: state.rewards,
            fullEnabled: true,
          ),
          const SizedBox(height: MjGrid.s3),
          MjPillButton(
            label: analyzing
                ? '合盘分析中…'
                : (analysisError != null
                    ? '重试合盘 · 不扣积分'
                    : _mode == InterpretMode.local
                        ? '查看本地模板 · 免费'
                        : '开始合盘分析 · ${interpretCostLabel('heming', _mode, state.rewards)}'),
            onPressed:
                (_chartA != null && _chartB != null && !analyzing)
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
            // 追问
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _followUp,
                    style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13.5,
                        color: MjColors.textPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '针对这份合盘继续追问…',
                      hintStyle: TextStyle(color: MjColors.textMuted),
                      filled: true,
                      fillColor: MjColors.goldBright.withValues(alpha: 0.03),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color:
                                MjColors.goldLine.withValues(alpha: 0.25)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: MjColors.goldLine),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: MjGrid.s2),
                GestureDetector(
                  onTap: analyzing || _followUp.text.trim().isEmpty
                      ? null
                      : () {
                          final q = _followUp.text.trim();
                          _followUp.clear();
                          _runAnalysis(question: q);
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: MjColors.goldBright.withValues(alpha: 0.14),
                      border: Border.all(
                          color:
                              MjColors.goldLine.withValues(alpha: 0.4)),
                    ),
                    child: Text('追问',
                        style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13,
                            color: MjColors.goldBright)),
                  ),
                ),
              ],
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

  Widget _chartSummary(String label, ZiweiChart chart) {
    final palaceOf = (String name) {
      for (final p in chart.palaces) {
        if (p.name == name) return p;
      }
      return null;
    };
    final fuqi = palaceOf('夫妻');
    final fude = palaceOf('福德');
    String starsOf(Palace? p) {
      if (p == null) return '—';
      final main = p.stars.where((s) => s.type == 'major').map((s) => s.name);
      return main.isEmpty ? '空宫' : main.join('·');
    }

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
          _kv('命宫', '${chart.palaces.where((p) => p.isMingGong).firstOrNull?.name ?? '—'} · ${chart.mingZhu ?? '—'}/${chart.shenZhu ?? '—'}'),
          _kv('夫妻宫', starsOf(fuqi)),
          _kv('福德宫', starsOf(fude)),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 62,
              child: Text(k,
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted)),
            ),
            Expanded(
              child: Text(v,
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.textSecondary)),
            ),
          ],
        ),
      );

}
