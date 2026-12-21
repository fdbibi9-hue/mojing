/// 吠陀占星（Jyotish）：恒星黄道 + 整宫 + 二十七宿 + Vimshottari 大运。
///
/// 三处与西洋盘不同，界面上必须写清楚，否则用户会拿两套盘对照着吵：
/// - 黄道：恒星（减 Lahiri 岁差），不是回归黄道；
/// - 宫位：整宫制，上升所在整宫即第 1 宫；
/// - 运期：由月亮所在宿决定大运起点。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/types.dart';
import '../engine/vedic/vedic_engine.dart';
import '../remote/ai_api.dart';
import '../data/local_templates.dart';
import '../widgets/method_intro.dart';
import '../widgets/interpret_mode_bar.dart';
import '../widgets/model_picker.dart';
import '../widgets/interpret_result.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/forms.dart';
import '../widgets/page_shell.dart';
import '../widgets/pan_board.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';

class VedicPage extends StatefulWidget {
  const VedicPage({super.key, this.initial});

  final BirthInfo? initial;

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

  /// 出生地经纬度。缺省成都——与主要用户分布一致，但界面明确提示可改。
  double _lat = 30.67;
  double _lon = 104.07;

  void _cast(BirthInfo birth) {
    setState(() {
      _busy = true;
      _error = null;
      _interp.clear();
    });
    try {
      final chart = VedicEngine.build(
        birth,
        now: DateTime.now(),
        latitude: _lat,
        longitude: _lon,
      );
      AppScope.read(context).rememberBirth(birth);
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

  /// 切换解读档位：已解读过的档位直接显示缓存，不重复请求/扣费。
  void _switchMode(InterpretMode m) {
    if (_mode == m) {
      if (_interp.textFor(m) == null &&
          _interp.errorFor(m) == null &&
          !_interp.isBusy(m)) {
        _interpret(mode: m);
      }
      return;
    }
    setState(() => _mode = m);
    if (_interp.textFor(m) == null &&
        _interp.errorFor(m) == null &&
        !_interp.isBusy(m)) {
      _interpret(mode: m);
    }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MjBoardTitle(
          caption: 'JYOTISH · 吠陀占星',
          title: '上升 ${c.lagnaName} ${c.lagnaDegree.toStringAsFixed(2)}°',
          subtitle: '月宿 ${kNakshatras[c.moonNakshatra].$1}'
              '（${kNakshatras[c.moonNakshatra].$2}）· 第 ${c.moonPada} 足',
        ),
        const SizedBox(height: MjGrid.s3),
        MjBoard(
          children: [
            MjBoardBlock(
              title: '当前运期',
              child: MjBoardText(lines: [c.currentDashaLine]),
            ),
            MjBoardBlock(
              title: '九曜落宫',
              child: MjBoardTable(
                head: const ['曜', '宫', '星座 · 度', '宿 · 足', '庙'],
                rows: [
                  for (final g in c.grahas)
                    [
                      g.name,
                      '${g.house} 宫',
                      '${g.rashiName} ${g.degreeInRashi.toStringAsFixed(1)}°',
                      '${g.nakshatraName}·${g.pada}',
                      [
                        if (g.dignity != null) g.dignity!,
                        if (g.isRetrograde) '逆',
                      ].join(' '),
                    ],
                ],
              ),
            ),
            MjBoardBlock(
              title: 'Vimshottari 大运',
              child: MjBoardCells(
                cols: 3,
                cells: [
                  for (final m in c.mahadashas)
                    MjBoardCellData(
                      head: '${m.start.year}-${m.start.month.toString().padLeft(2, '0')}',
                      main: m.lordName,
                      sub: '${m.years.toStringAsFixed(1)} 年 · 至 '
                          '${m.end.year}-${m.end.month.toString().padLeft(2, '0')}',
                      accent: m.isCurrent,
                    ),
                ],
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
        const SizedBox(height: MjGrid.s6),
        const MjSectionTitle(index: '解读', title: 'AI 解读'),
        const SizedBox(height: MjGrid.s3),
        InterpretModeBar(
          mode: _mode,
          onChanged: (m) => _switchMode(m),
          system: 'standard',
          rewards: state.rewards,
          fullEnabled: false,
          fullHint: '吠陀占星暂未收录完整口径资料',
        ),
        const SizedBox(height: MjGrid.s2),
        const Align(
          alignment: Alignment.centerRight,
          child: ModelPickerButton(),
        ),
        const SizedBox(height: MjGrid.s3),
        if (aiError != null)
          MjNotice(
            text: aiError,
            tone: MjNoticeTone.warn,
            action: state.isLoggedIn
                ? null
                : () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AuthPage()),
                    ),
            actionLabel: state.isLoggedIn ? null : '去登录',
          ),
        if (aiBusy)
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s3),
            child: InterpretProgressCard(
              progress: _interp.progressFor(_mode),
              mode: _mode,
              label: '吠陀占星 · AI 解读生成中',
            ),
          )
        else if (aiText != null)
          InterpretResultCard(
            title: '吠陀占星 · ${_mode.label}',
            text: aiText,
          )
        else
          MjPillButton(
            label: aiError != null
                ? '重试 · 不扣积分'
                : (_mode == InterpretMode.local
                    ? '查看本地模板 · 免费'
                    : '请求解读 · ${interpretCostLabel('standard', _mode, state.rewards)}'),
            expand: true,
            onPressed: () => _interpret(),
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
