/// 紫微斗数：出生信息 → 排盘 → 盘面 → 解读。
///
/// 三态：表单 / 排盘中 / 结果。结果页把「盘面」放在最前，
/// 因为用户来这里第一眼要看的是盘，不是解读按钮。
library;

import '../ui_kit.dart';

import '../data/schools.dart';
import '../data/chart_knowledge.dart';
import '../data/local_templates.dart';
import '../design/tokens.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/method_intro.dart';
import '../widgets/chart_board.dart';
import 'chart_cross_nav.dart';
import '../widgets/forms.dart';
import '../widgets/interpret_result.dart';
import '../widgets/interpret_session.dart';
import '../widgets/followup_panel.dart';
import '../widgets/page_shell.dart';
import '../widgets/vip1_group_dialog.dart';
import '../widgets/school_chips.dart';
import '../widgets/states.dart';
import 'auth_page.dart';
import 'knowledge_star_page.dart';
import '../engine/local_conclusion.dart';
import '../widgets/local_conclusion_card.dart';
import '../widgets/chart_guide.dart';
import '../widgets/chart_knowledge_links.dart';
import 'dataset_page.dart';

class ChartPage extends StatefulWidget {
  const ChartPage({
    super.key,
    this.initial,
    this.initialAsk,
    this.autoCast = false,
  });

  final BirthInfo? initial;
  final bool autoCast;

  /// 从综合页带入的合参问题。只预填提示，绝不自动发起解读。
  final String? initialAsk;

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

  final GlobalKey _followAnchor = GlobalKey();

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
  String? _followPrefill;
  int _followNonce = 0;

  static const List<String> _ziweiSuggestions = [
    '命宫及相关宫位的整体格局怎样？请结合主星与四化用大白话说明',
    '当前大限与今年流年四化重点是什么？',
    '事业官禄与财帛宫怎么看？',
    '夫妻宫感情与相处有何提示？',
  ];

  static const Map<String, List<String>> _ziweiCategories = {
    '命宫格局': [
      '命宫三方四正格局如何？请结合主星与四化说明',
      '命宫空宫或借星时该怎么理解？',
    ],
    '岁运四化': [
      '当前大限与今年流年四化重点是什么？',
      '下一限与明年流年有哪些转折要提前准备？',
    ],
    '事业财帛': [
      '事业官禄与财帛宫怎么看？',
      '近期求财与职业选择要注意哪些宫位联动？',
    ],
    '感情相处': [
      '夫妻宫感情与相处有何提示？',
      '人际仆役与迁移宫对我外出合作有何影响？',
    ],
  };

  static const List<String> _ziweiExtra = [
    '福德宫与精神状态有什么提示？',
    '疾厄宫健康方面需要注意什么？',
    '田宅与家庭资产如何经营？',
    '把上面的建议整理成具体行动清单',
  ];

  bool get _canFollowUp {
    final aiText = _interp.textFor(_mode);
    return !_interp.isBusy(_mode) &&
        aiText != null &&
        aiText.trim().isNotEmpty &&
        _chart != null;
  }

  void _openStarKnowledge(String star, String topicKey) {
    AppScope.read(context).triggerHaptic();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => KnowledgeStarPage(star: star, topicKey: topicKey),
      ),
    );
  }

  void _askPalace(Palace palace) {
    final chart = _chart;
    if (chart == null) return;
    AppScope.read(context).triggerHaptic();
    if (!_canFollowUp) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              '请先完成快速或完整 AI 解读，再针对此宫位追问',
              style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
            ),
            duration: Duration(milliseconds: 1800),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    setState(() {
      _followPrefill = composePalaceFollowUpDraft(chart, palace);
      _followNonce++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _followAnchor.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: MjMotion.panel,
        curve: MjMotion.softOut,
        alignment: 0.08,
      );
    });
  }

  void _cast(BirthInfo birth) {
    final state = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
      _interp.clear();
      _followPrefill = null;
      _followNonce = 0;
    });
    try {
      final chart = generateChart(
        birth,
        lunar: state.lunar,
        now: DateTime.now(),
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      state.rememberBirth(birth, kind: 'ziwei');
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
      title: '紫微斗数',
      subtitle: _chart == null ? '输入出生信息' : '点击宫位看星曜明细',
      actions: [
        if (_chart != null)
          TextButton(
            onPressed: () => setState(() {
              _chart = null;
              _interp.clear();
              _followPrefill = null;
              _followNonce = 0;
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
          if (widget.initialAsk != null && widget.initialAsk!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: MjGrid.s3),
              child: MjNotice(
                text:
                    '已带入合参问题，请排盘后手动点击「开始快速解读」或「开始完整解读」。\n${widget.initialAsk}',
              ),
            ),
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
        LocalConclusionCard(
          conclusion: concludeZiwei(chart),
          onStartGuide: () => showChartGuide(
            context,
            title: '带我看懂这张紫微盘',
            steps: [
              const ChartGuideStep(
                title: '先看命宫——代表你自己',
                body: '命宫是盘里代表「你」的那一格。有主星就先看主星气质；如果空着，就看对面宫位和相关宫位借来的星。',
              ),
              const ChartGuideStep(
                title: '再看财、官等关键宫',
                body: '命、财、官、外出相关的宫位会互相影响。单独盯一颗星容易偏，合在一起看更稳。',
              ),
              ChartGuideStep(
                title: '五行局与身宫',
                body: '本盘五行局是「${chart.wuxingJuName}」（一种整体气质标签）。把身宫和命宫一起看，性格更完整。',
              ),
              const ChartGuideStep(
                title: '最后看十年运与当年运',
                body: '原盘是底色；大限大约十年一段像换舞台；流年是当年节奏。先看懂自己，再看运势。',
              ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('ziwei-detail-expand'),
            initiallyExpanded: true,
            tilePadding: EdgeInsets.zero,
            title: Text(
              '详细盘面（十二宫、十年运、当年运，可收起）',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MjColors.textSecondary,
              ),
            ),
            children: [
        // 盘面：本命 / 大限 / 流年 + 三方四正 + 四化详情，与网页端同一套交互
        ChartBoard(
          chart: chart,
          canAskPalace: _canFollowUp,
          onAskPalace: _askPalace,
          onOpenStarKnowledge: _openStarKnowledge,
          onPalaceTap: (p) => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => PalaceDetailSheet(palace: p),
          ),
        ),
            ],
          ),
        ),

        const SizedBox(height: MjGrid.s4),
        ChartCrossNavBar(
          switchContext: ChartSwitchContext(
            currentMethodId: 'ziwei',
            birth: chart.birthInfo,
          ),
        ),
        const SizedBox(height: MjGrid.s6),
        InterpretSessionPanel(
          mode: _mode,
          onModeChanged: _switchMode,
          system: 'ziwei',
          rewards: state.rewards,
          fullEnabled: true,
          methodId: 'ziwei',
          error: aiError,
          loggedIn: state.isLoggedIn,
          onLogin: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AuthPage()),
          ),
          busy: aiBusy,
          progress: _interp.progressFor(_mode),
          progressLabel: '紫微斗数 · AI 解读生成中',
          text: aiText,
          resultTitle: '紫微斗数 · ${_mode.label}',
          onStart: () => _interpret(),
          followUp: (!aiBusy &&
                  aiText != null &&
                  aiText.trim().isNotEmpty &&
                            _chart != null)
              ? KeyedSubtree(
                  key: _followAnchor,
                  child: FollowUpPanel(
                    key: ValueKey('ziwei-followup-${_mode.key}-${aiText.hashCode}'),
                    suggestions: _ziweiSuggestions,
                    suggestionCategories: _ziweiCategories,
                    extraSuggestions: _ziweiExtra,
                    hintText: '针对这张紫微命盘继续追问…',
                    prefillText: _followPrefill,
                    prefillNonce: _followNonce,
                    baseMessages: [
                      {
                        'role': 'user',
                        'content': '请综合解读这张紫微命盘（${_mode.label}）',
                      },
                      {'role': 'assistant', 'content': aiText},
                    ],
                    onAsk: (question, history, {required requestId, onProgress}) {
                      final st = AppScope.read(context);
                      final c = _chart!;
                      final payload = _chartPayload(c);
                      return _ai.interpretZiwei(
                        token: st.token ?? '',
                        chart: payload,
                        facts: ziweiFactsFromChart(payload),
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
                        method: 'ziwei',
                        title: '紫微斗数 · 追问',
                        person: _chart?.birthInfo.name ?? '未命名',
                        mode: _mode.key,
                        text: '问：$q\n\n$ans',
                        model: modelId,
                        scope: AppScope.read(context).user?.id ?? 'guest',
                      );
                    },
                  ),
                )
              : null,
        ),
        const SizedBox(height: MjGrid.s4),
        ChartKnowledgeLinks(
          terms: ziweiKnowledgeTerms(_chart!),
          onTap: _openKnowledgeTerm,
        ),
        const SizedBox(height: MjGrid.s8),
      ],
    );
  }

  void _openKnowledgeTerm(ChartKnowledgeTerm term) {
    if (term.kind == 'star' && term.star != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => KnowledgeStarPage(
            star: term.star!,
            topicKey: term.topic ?? 'overview',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DatasetPage(
          initialId: term.datasetId ?? 'ziwei',
          initialQuery: term.query,
        ),
      ),
    );
  }
}
