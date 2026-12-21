/// 子平八字：四柱 → 十神 → 藏干 → 大运 → 流年。
///
/// 与紫微同理：先给盘面，再给解读。八字的信息密度比紫微低，
/// 所以四柱可以做得很大——一屏之内看完最好。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/constants.dart'
    show kHeavenlyStems, fixIndex;
import '../engine/types.dart';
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

class BaziPage extends StatefulWidget {
  const BaziPage({super.key, this.initial});

  final BirthInfo? initial;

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

  void _cast(BirthInfo birth) {
    final state = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
      _interp.clear();
    });
    try {
      // 八字以节气立年月，起运岁需要交节时刻；本版未取节气表，
      // 起运按 3 岁估算并在界面上明示——宁可说"估算"，也不装作精确。
      final chart = BaziEngine.build(
        birth,
        lunar: state.lunar,
        now: DateTime.now(),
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
      final localText = _localTemplate(chart);
      setState(() => _interp.setSuccess(m, localText));
      AiHistoryStore.add(
        method: 'bazi',
        title: '四柱八字',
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
  String _localTemplate(BaziChart c) => baziLocalText(c);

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
      title: '子平八字',
      subtitle: _chart == null ? '输入出生信息' : '四柱 · 十神 · 大运',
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MjBoardTitle(
          caption: 'BA ZI · 四柱八字',
          title: c.fourPillars.join(' '),
          subtitle: '日主 $stemName（${c.dayMasterElement}）· ${c.strengthNote}',
        ),
        const SizedBox(height: MjGrid.s3),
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
              child: MjBoardCells(
                cols: 4,
                cells: [
                  for (final d in c.daYunList)
                    MjBoardCellData(
                      head: '${d.startAge}–${d.endAge} 岁',
                      main: d.ganZhi,
                      sub: d.tenGod.label,
                      accent: d.isCurrent,
                    ),
                ],
              ),
            ),
            MjBoardBlock(
              title: '流年',
              child: MjBoardCells(
                cols: 4,
                cells: [
                  for (final y in c.liuNianList)
                    MjBoardCellData(
                      head: '${y.year}',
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
                  '五行权重：本气 1.0、中气 0.5、余气 0.3。'
                  '强弱只做同党占比粗判，不给用神——用神要格局与调候，流派分歧太大。',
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
          fullHint: '八字暂未收录完整口径资料',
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
              label: '四柱八字 · AI 解读生成中',
            ),
          )
        else if (aiText != null)
          InterpretResultCard(
            title: '四柱八字 · ${_mode.label}',
            text: aiText,
          )
        else
          MjPillButton(
            label: aiError != null
                ? '重试 · 不扣积分'
                : _mode == InterpretMode.local
                    ? '查看本地模板 · 免费'
                    : '请求解读 · ${interpretCostLabel('standard', _mode, state.rewards)}',
            expand: true,
            onPressed: () => _interpret(),
          ),
        const SizedBox(height: MjGrid.s8),
      ],
    );
  }
}

