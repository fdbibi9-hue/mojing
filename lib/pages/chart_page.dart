/// 紫微斗数：出生信息 → 排盘 → 盘面 → 解读。
///
/// 三态：表单 / 排盘中 / 结果。结果页把「盘面」放在最前，
/// 因为用户来这里第一眼要看的是盘，不是解读按钮。
library;

import 'package:flutter/material.dart';

import '../data/schools.dart';
import '../data/local_templates.dart';
import '../design/tokens.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/method_intro.dart';
import '../widgets/chart_board.dart';
import '../widgets/forms.dart';
import '../widgets/interpret_mode_bar.dart';
import '../widgets/model_picker.dart';
import '../widgets/interpret_result.dart';
import '../widgets/page_shell.dart';
import '../widgets/school_chips.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';

class ChartPage extends StatefulWidget {
  const ChartPage({super.key, this.initial});

  final BirthInfo? initial;

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage> {
  final AiApi _ai = const AiApi();
  ZiweiChart? _chart;
  String? _error;
  bool _busy = false;

  final InterpretCache _interp = InterpretCache();

  /// 流派（默认第一个；只影响解读口径）
  int _school = 0;

  /// 解读档位（本地 / 快速 / 完整）
  InterpretMode _mode = InterpretMode.quick;

  void _cast(BirthInfo birth) {
    final state = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
      _interp.clear();
    });
    try {
      final chart = generateChart(
        birth,
        lunar: state.lunar,
        now: DateTime.now(),
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      state.rememberBirth(birth);
      setState(() {
        _chart = chart;
        _busy = false;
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

  Future<void> _interpret({InterpretMode? mode}) async {
    final chart = _chart;
    if (chart == null) return;
    final m = mode ?? _mode;
    final state = AppScope.read(context);
    if (m == InterpretMode.local) {
      // 本地模板：不联网、不耗积分、最快
      final localText = _localTemplate(chart);
      setState(() => _interp.setSuccess(m, localText));
      AiHistoryStore.add(
        method: 'ziwei',
        title: '紫微斗数',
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
      final payload = _chartPayload(chart);
      final res = await _ai.interpretZiwei(
        token: state.token!,
        chart: payload,
        facts: ziweiFactsFromChart(payload),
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
          method: 'ziwei',
          title: '紫微斗数',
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
  String _localTemplate(ZiweiChart c) => ziweiLocalText(c);

  /// 传给 `/api/interpret` 的完整命盘 JSON：`ZiweiChart.toJson()` + `birthInfo`。
  /// 服务端 `chartToPromptText()` 需要 birthInfo 与十二宫星曜全量；
  /// 另附 `ziweiFactsFromChart()` 作为服务端校验失败时的兜底事实层。
  Map<String, dynamic> _chartPayload(ZiweiChart c) {
    final j = c.toJson();
    j['birthInfo'] = {
      'year': c.birthInfo.year,
      'month': c.birthInfo.month,
      'day': c.birthInfo.day,
      'hour': c.birthInfo.hour,
      'gender': c.birthInfo.gender,
      if (c.birthInfo.name != null) 'name': c.birthInfo.name,
      if (c.birthInfo.city != null) 'city': c.birthInfo.city,
      if (c.birthInfo.longitude != null) 'longitude': c.birthInfo.longitude,
    };
    j['daXians'] = [
      for (final d in c.daXians)
        {
          'startAge': d.startAge,
          'endAge': d.endAge,
          'palaceBranch': d.branch,
          'palaceName': c.palaces
              .where((p) => p.branch == d.branch)
              .map((p) => p.name)
              .fold<String>('', (a, b) => b),
          'stemIndex': d.stem,
        },
    ];
    return j;
  }

  /// 切换解读档位：优先显示该档已有结果；没有才请求，切回不会重复扣费。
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
      title: '紫微斗数',
      subtitle: _chart == null ? '输入出生信息' : '点击宫位看星曜明细',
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
          else if (_chart == null) ...[
            const MethodIntroCard(methodId: 'ziwei', name: '紫微斗数', subtitle: '十二宫 · 十四主星 · 四化'),
            BirthForm(initial: widget.initial ?? AppScope.read(context).lastBirth, onSubmit: _cast),
          ] else
            _result(_chart!),
        ],
      ),
    );
  }

  Widget _result(ZiweiChart chart) {
    final state = AppScope.read(context);
    final aiText = _interp.textFor(_mode);
    final aiError = _interp.errorFor(_mode);
    final aiBusy = _interp.isBusy(_mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (schoolsOf('ziwei').length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s3),
            child: SchoolChips(
              schools: schoolsOf('ziwei'),
              index: _school,
              onChanged: (i) => setState(() => _school = i),
            ),
          ),
        // 盘面：本命 / 大限 / 流年 + 三方四正 + 四化详情，与网页端同一套交互
        ChartBoard(
          chart: chart,
          onPalaceTap: (p) => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => PalaceDetailSheet(palace: p),
          ),
        ),

        const SizedBox(height: MjGrid.s6),
        const MjSectionTitle(index: '解读', title: 'AI 解读'),
        const SizedBox(height: MjGrid.s3),
        InterpretModeBar(
          mode: _mode,
          onChanged: (m) => _switchMode(m),
          system: 'ziwei',
          rewards: state.rewards,
          fullEnabled: true,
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
              label: '紫微斗数 · AI 解读生成中',
            ),
          )
        else if (aiText != null)
          InterpretResultCard(
            title: '紫微斗数 · ${_mode.label}',
            text: aiText,
          )
        else
          MjPillButton(
            label: aiError != null
                ? '重试 · 不扣积分'
                : _mode == InterpretMode.local
                    ? '查看本地模板 · 免费'
                    : '请求解读 · ${interpretCostLabel('ziwei', _mode, state.rewards)}',
            expand: true,
            onPressed: () => _interpret(),
          ),
        const SizedBox(height: MjGrid.s8),
      ],
    );
  }

}
