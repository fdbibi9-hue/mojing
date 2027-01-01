/// 术数工作台：一门术数从输入到结果的全流程。
///
/// 设计原则：**一套页面跑 25 门**。
/// 页面按 `ShushuDef.input` 选表单、按 `id` 走对应引擎、按 `ShushuResult.diagram`
/// 选图形渲染器。新增一门术数只需在 registry 注册 + 在这里加一个 case，
/// 不需要复制一整个页面——网页版就是每门一个页面，最后 25 份排版互相不一致。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../data/mbti_bank.dart';
import '../data/method_notes.dart';
import '../data/schools.dart';
import '../design/tokens.dart';
import '../engine/bazi/bazi_engine.dart';
import '../engine/bazi/hour_reverse.dart';
import '../engine/iztro/constants.dart'
    show fixIndex, kEarthlyBranches, kHeavenlyStems;
import '../engine/lunar_bridge.dart';
import '../engine/shushu/astro_arts.dart';
import '../engine/shushu/calendar_arts.dart';
import '../engine/shushu/cards.dart';
import '../engine/shushu/eastern_extended.dart';
import '../engine/shushu/folk_arts.dart';
import '../engine/shushu/hexagram.dart';
import '../engine/shushu/misc_arts.dart';
import '../engine/shushu/models.dart';
import '../engine/shushu/qimen.dart';
import '../engine/shushu/registry.dart';
import '../engine/shushu/western_extended.dart';
import '../engine/shushu/western_lifestyle.dart';
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../remote/auth_api.dart' show MjRewards;
import '../remote/history_api.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/forms.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/reverse_form.dart';
import '../widgets/school_chips.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import 'chart_cross_nav.dart';
import '../widgets/shushu_result_view.dart';
import '../widgets/method_intro.dart';
import '../widgets/surface.dart';
import '../widgets/interpret_mode_bar.dart';
import '../widgets/interpret_result.dart';
import '../widgets/interpret_session.dart';
import '../widgets/followup_panel.dart';
import 'auth_page.dart';
import 'comprehensive_page.dart';
import 'dataset_page.dart';
import '../state/copy_text.dart';

class ShushuWorkbenchPage extends StatefulWidget {
  const ShushuWorkbenchPage({
    super.key,
    required this.id,
    this.trial,
    this.embedded = false,
    this.initialBirth,
    this.initialMoment,
    this.initialHourBranch,
    this.initialQuestion,
    this.autoCast = false,
  });

  final String id;
  final BirthInfo? initialBirth;
  final DateTime? initialMoment;
  final int? initialHourBranch;
  final String? initialQuestion;
  final bool autoCast;

  /// 为 true 时只输出排盘主体（卷首与页面骨架由各门独立页面文件自行绘制）。
  final bool embedded;

  /// 试运行说明：目录里标为「整理中 / 暂不开放」的体系，
  /// 借用同一套排盘要素演示，必须把这句说明摆在输入区最前面，
  /// 不能让用户以为这就是正式口径。
  final String? trial;

  @override
  State<ShushuWorkbenchPage> createState() => _ShushuWorkbenchPageState();
}

class _ShushuWorkbenchPageState extends State<ShushuWorkbenchPage> {
  late final ShushuDef def;
  final AiApi _ai = const AiApi();

  ShushuResult? _result;
  String? _error;
  bool _busy = false;
  ShushuResult Function()? _lastBuild;
  Map<String, dynamic>? _lastInput;
  BirthInfo? _lastBirth;
  DateTime? _lastMoment;
  int? _lastHourBranch;

  /// 这次排盘用的输入（method/datetime/seed/numbers…）。
  /// 服务器解读会拿它自己重排一遍盘，不给就会判「未知术数方法」。
  Map<String, dynamic> _aiInput = const {};

  // AI 解读
  InterpretMode _mode = InterpretMode.quick;

  final InterpretCache _interp = InterpretCache();

  // 各表单的状态
  final Map<String, TextEditingController> _texts = {};
  MbtiBank _mbtiBank = MbtiBank.formG;
  final Map<int, int> _mbtiAnswers = {};
  Spread _spread = kTarotSpreads[1];

  // 流派（默认第一个）
  int _schoolIndex = 0;

  // 手相 / 面相：照片（data URL）与类型
  String? _xiangImage;
  String _xiangKind = 'face';
  BirthInfo? _baZhaiBirth;

  @override
  void initState() {
    super.initState();
    def = shushuById(widget.id) ??
        const ShushuDef(
          id: 'unknown',
          name: '术数方法',
          category: '杂',
          input: ShushuInput.none,
          brief: '该术数暂未开放',
        );
    _texts['question'] = TextEditingController(text: widget.initialQuestion ?? '');
    _texts['name'] = TextEditingController();
    _texts['surname'] = TextEditingController();
    _texts['given'] = TextEditingController();

    // 草稿：填到一半划走，回来还在
    for (final c in _texts.values) {
      c.addListener(_saveDraft);
    }
    DraftStore.load(_draftKey).then((d) {
      if (!mounted || d.isEmpty) return;
      setState(() {
        if (widget.initialQuestion == null || widget.initialQuestion!.isEmpty) {
          _texts['question']!.text = '${d['question'] ?? ''}';
        }
        _texts['name']!.text = '${d['name'] ?? ''}';
        _texts['surname']!.text = '${d['surname'] ?? ''}';
        _texts['given']!.text = '${d['given'] ?? ''}';
        if (d['xiangKind'] is String) _xiangKind = d['xiangKind'] as String;
        if (d['mbtiBank'] is String) {
          _mbtiBank = (d['mbtiBank'] as String) == 'formM'
              ? MbtiBank.formM
              : MbtiBank.formG;
        }
        final ans = d['mbtiAnswers'];
        if (ans is Map) {
          _mbtiAnswers
            ..clear()
            ..addAll({
              for (final e in ans.entries)
                if (e.key is String && e.value is num)
                  int.parse('${e.key}'): (e.value as num).toInt(),
            });
        }
      });
    });

    if (widget.autoCast && !def.aiOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _result != null) return;
        if (def.input == ShushuInput.birth && widget.initialBirth != null) {
          _runBirth(widget.initialBirth!);
        } else if (def.input == ShushuInput.moment) {
          final dt = widget.initialMoment ?? DateTime.now();
          final hb = widget.initialHourBranch ??
              ChartSwitchContext.hourBranchFromClockHour(dt.hour);
          _runMoment(dt, hb);
        }
      });
    }
  }

  String get _draftKey => 'shushu.${widget.id}';

  /// 历史记录跟着账号走：登录按 userId，未登录落 guest
  String _historyScope() {
    final user = AppScope.read(context).user;
    final id = user?.id ?? '';
    return id.isEmpty ? 'guest' : id;
  }

  void _saveDraft() {
    DraftStore.save(_draftKey, {
      'question': _texts['question']?.text ?? '',
      'name': _texts['name']?.text ?? '',
      'surname': _texts['surname']?.text ?? '',
      'given': _texts['given']?.text ?? '',
      'xiangKind': _xiangKind,
      'mbtiBank': _mbtiBank == MbtiBank.formM ? 'formM' : 'formG',
      'mbtiAnswers': {
        for (final e in _mbtiAnswers.entries) '${e.key}': e.value,
      },
    });
  }

  /// 历史记录面板：点一条就把当时的输入塞回表单，再起一次课
  void _openHistory() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FutureBuilder<List<CastHistoryEntry>>(
        future: HistoryStore.load(scope: _historyScope()),
        builder: (context, snap) {
          final all = snap.data ?? const <CastHistoryEntry>[];
          final mine = all.where((e) => e.method == def.id).toList();
          return MjGlassSheet(
            padding: const EdgeInsets.fromLTRB(
              MjGrid.s5, MjGrid.s3, MjGrid.s5, MjGrid.s4,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.7,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Text(
                  '${def.name} · 历史记录（${mine.length}）',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 18,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s3),
                if (mine.isEmpty)
                  Text(
                    '还没有记录。起一次课就会自动记下来。',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted,
                    ),
                  ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final e in mine)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            e.headline.isEmpty ? e.title : e.headline,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 13,
                              color: MjColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            DateTime.fromMillisecondsSinceEpoch(e.at)
                                .toString()
                                .substring(0, 16),
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11,
                              color: MjColors.textMuted,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            setState(() {
                              _texts['question']!.text =
                                  '${e.input['question'] ?? ''}';
                              _texts['name']!.text = '${e.input['name'] ?? ''}';
                              _texts['surname']!.text =
                                  '${e.input['surname'] ?? ''}';
                              _texts['given']!.text =
                                  '${e.input['given'] ?? ''}';
                            });
                            _saveDraft();
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  // -------------------------------------------------------------------
  // 计算
  // -------------------------------------------------------------------

  LunarSnapshot _snap(DateTime date, int hourBranch) {
    final state = AppScope.read(context);
    return state.lunar.fromSolar(
      date.year,
      date.month,
      date.day,
      hourBranch,
    );
  }

  String _dateLabel(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// 60 甲子序号
  int _gzIndex(int stem, int branch) {
    for (var n = 0; n < 60; n++) {
      if (n % 10 == fixIndex(stem, 10) && n % 12 == fixIndex(branch)) return n;
    }
    return 0;
  }

  void _run(ShushuResult Function() build, {Map<String, dynamic>? input}) {
    _lastBuild = build;
    _lastInput = input;
    setState(() {
      _aiInput = input == null
          ? {'method': def.id}
          : {'method': def.id, ...input};
      _busy = true;
      _error = null;
      _interp.clear();
    });
    try {
      final r = build();
      setState(() {
        _result = r;
        _busy = false;
      });
      // 记历史、清草稿（提交成功才算数）
      final entry = CastHistoryEntry(
        method: def.id,
        title: def.name,
        headline: r.headline,
        input: Map<String, dynamic>.from(_aiInput),
        at: DateTime.now().millisecondsSinceEpoch,
      );
      HistoryStore.add(entry, scope: _historyScope());
      // 同步到云端（换设备登录同一账号也能看到）；失败不影响本地
      final token = AppScope.read(context).token;
      if (token != null && token.isNotEmpty) {
        unawaited(const HistoryApi().add(token, entry).catchError((_) {}));
      }
      DraftStore.clear(_draftKey);
    } on ShushuException catch (e) {
      setState(() {
        _error = e.message;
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

  Future<void> _interpret() async {
    final r = _result;
    if (r == null) return;
    final state = AppScope.read(context);
    final m = _mode;
    if (!state.isLoggedIn) {
      setState(() => _interp.setError(m, '解读需要登录。点下方按钮登录后再试。'));
      return;
    }

    setState(() {
      _interp.setBusy(m, true);
      _interp.setError(m, null);
    });
    final reqId = _interp.requestIdFor(m, newRequestId);
    var ok = false;
    try {
      final q = _texts['question']?.text.trim() ?? '';
      final input = _aiInput.isEmpty ? {'method': r.kind} : _aiInput;
      final res = await _ai.interpretShushu(
        token: state.token!,
        input: input,
        messages: [
          (
            role: 'user',
            content: q.isNotEmpty
                ? q
                : '请解读这张盘面：先说结构特点，再给可执行的建议。'
                    '不要对未来作确定性断言。'
          ),
        ],
        facts: factsOfResult(r) +
            (methodNoteOf(def.id) == null
                ? ''
                : '\n\n【本门口径资料】\n${methodNoteOf(def.id)!.detail}') +
            (schoolsOf(def.id).isEmpty
                ? ''
                : schoolPrompt(
                    schoolsOf(def.id)[
                        _schoolIndex.clamp(0, schoolsOf(def.id).length - 1)],
                  )),
        mode: m,
        modelId: state.selectedModelId?.toString(),
        requestId: reqId,
        onProgress: (p) {
          if (mounted && _interp.isBusy(m)) {
            setState(() => _interp.setProgress(m, p));
          }
        },
      );
      if (!mounted || _result != r) return;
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
          method: 'shushu:${def.id}',
          title: def.name,
          mode: m.key,
          text: res.text,
          model: state.selectedModelId?.toString(),
          scope: _historyScope(),
        );
      }
    } catch (e) {
      if (mounted && _result == r) {
        setState(() => _interp.setError(m, friendlyAiError(e, fallback: '解读暂时未完成，请稍后再试。')));
      }
    } finally {
      if (mounted) {
        setState(() => _interp.finish(m, reqId, success: ok));
      }
    }
  }

  // -------------------------------------------------------------------
  // 构建
  // -------------------------------------------------------------------

  /// 切换解读档位：只切换展示，已有结果直接显示；绝不自动发起解读。
  void _switchMode(InterpretMode m) {
    if (_mode == m) return;
    setState(() => _mode = m);
  }

  Widget _buildBody() {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.trial != null) ...[
            MjNotice(text: widget.trial!, tone: MjNoticeTone.warn),
            const SizedBox(height: MjGrid.s3),
          ],
          if (_error != null) ...[
            MjNotice(
              text: '$_error\n请核对输入后点「重试起课」。同一份输入可直接重试，不必重新填写。',
              tone: MjNoticeTone.error,
              action: _retryCast,
              actionLabel: '重试起课',
            ),
          ],
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s12),
              child: MjLoading(),
            )
          else if (_result == null) ...[
            MethodIntroCard(
              methodId: def.id,
              name: def.name,
              subtitle: '${def.category} · ${def.brief}',
              showTips: true,
            ),
            _buildInput(),
          ] else
            _buildResult(_result!),
        ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody();
    if (widget.embedded) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          MjGrid.s4,
          MjGrid.s3,
          MjGrid.s4,
          MjGrid.s12,
        ),
        child: body,
      );
    }
    return MjPageShell(
      title: def.name,
      subtitle: '${def.category} · ${def.brief}',
      actions: [
        TextButton(
          onPressed: _openHistory,
          child: Text(
            '历史',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: MjColors.goldLine,
            ),
          ),
        ),
        if (_result != null)
          TextButton(
            onPressed: () => setState(() {
              _result = null;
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
      child: body,
    );
  }

  Widget _buildInput() {
    if (def.id == 'mianxiang' || def.id == 'shouxiang' || def.id == 'face') {
      return _buildFaceInput();
    }
    if (def.aiOnly) return _buildAiOnlyInput();

    switch (def.input) {
      case ShushuInput.moment:
        return MomentPicker(
          submitLabel: '起课',
          onSubmit: (picked) => _runMoment(picked.date, picked.hourBranch),
        );
      case ShushuInput.number:
        return _buildNumberInput();
      case ShushuInput.birth:
        return BirthForm(
          submitLabel: '排盘',
          initial: widget.initialBirth ?? AppScope.read(context).lastBirth,
          onSubmit: _runBirth,
        );
      case ShushuInput.house:
        if (def.id == 'bazhai') return _buildBaZhaiInput();
        return HousePicker(
          onSubmit: (picked) => _run(
            () => xuanKongResult(
              buildXuanKong(
                yun: picked.yun,
                sittingMountain: picked.sitting,
                facingMountain: picked.facing,
              ),
              houseLabel: '坐${picked.sitting}向${picked.facing} · ${picked.yun}运',
            ),
          ),
        );
      case ShushuInput.name:
        return _buildNameInput();
      case ShushuInput.text:
        return _buildTextInput();
      case ShushuInput.pair:
        return _buildPairInput();
      case ShushuInput.image:
      case ShushuInput.none:
        return _buildAiOnlyInput();
    }
  }

  // ---- 时刻类 ----
  void _runMoment(DateTime date, int hourBranch) {
    _lastMoment = date;
    _lastHourBranch = hourBranch;
    final snap = _snap(date, hourBranch);
    final utc = DateTime.utc(date.year, date.month, date.day, hourBranch * 2)
        .subtract(const Duration(hours: 8));
    final label = _dateLabel(date);

    final castSeed = DateTime.now().millisecondsSinceEpoch % 2000000000;
    _run(input: {
      'method': def.id,
      'datetime': _isoMinute(date, hourBranch),
      'seed': castSeed,
    }, () {
      switch (def.id) {
        case 'meihua':
          return meihuaByTime(
            yearBranch: snap.yearBranchIndex,
            lunarMonth: snap.lunarMonth.abs(),
            lunarDay: snap.lunarDay,
            hourBranch: hourBranch,
            dateLabel: label,
          );
        case 'xiaoliuren':
          return xiaoLiuRen(
            lunarMonth: snap.lunarMonth.abs(),
            lunarDay: snap.lunarDay,
            hourBranch: hourBranch,
            dateLabel: label,
          );
        case 'qimen':
          final jq = snap.jieQiName;
          if (jq == null || jq.isEmpty) {
            throw ShushuException(
              '未能确定当日节气，奇门无法定局。'
              '请确认已联网或稍后重试——用「最近节气」猜会错局。',
            );
          }
          return qiMenResult(
            buildQiMen(
              jieQi: jq,
              dayGanZhiIndex: _gzIndex(snap.dayStemIndex, snap.dayBranchIndex),
              hourStemIndex: snap.hourStemIndex,
              hourBranchIndex: hourBranch,
            ),
            dateLabel: label,
          );
        case 'daliuren':
          return daLiuRenResult(
            buildDaLiuRen(
              utc: utc,
              dayStem: snap.dayStemIndex,
              dayBranch: snap.dayBranchIndex,
              hourBranch: hourBranch,
            ),
            dateLabel: label,
          );
        case 'taiyi':
          return taiYiResult(
            buildTaiYi(
              year: date.year,
              // 基准必须是本地零点：date 是本地时间，若用 DateTime.utc 作差，
              // 东八区会少 8 小时，08:00 前起课时 dayOfYear 少算一天 → 太乙局错位。
              dayOfYear: date.difference(DateTime(date.year)).inDays + 1,
            ),
            dateLabel: label,
          );
        case 'huangji':
          return huangJiResult(buildHuangJi(date.year), year: date.year);
        case 'wuyun':
          return wuYunResult(
            buildWuYunLiuQi(
              yearStem: snap.baziYearStem,
              yearBranch: snap.baziYearBranch,
            ),
            year: date.year,
          );
        case 'huangli':
          return huangLiResult(
            buildHuangLiDay(
              date: date,
              ganZhi:
                  '${kHeavenlyStems[fixIndex(snap.dayStemIndex, 10)]}'
                  '${kEarthlyBranches[fixIndex(snap.dayBranchIndex)]}',
              monthBranch: snap.baziMonthBranch,
              dayBranch: snap.dayBranchIndex,
            ),
          );
        case 'rune':
          // 同一时刻起课得同一结果：种子由日期与时辰算出，可复现
          return runeCast(
            seed: date.year * 10000 + date.month * 100 + date.day + hourBranch,
            question: _texts['question']?.text.trim(),
          );
        case 'dice':
          return diceCast(
            seed: date.year * 10000 +
                date.month * 100 +
                date.day +
                hourBranch * 7,
            question: _texts['question']?.text.trim(),
          );
        default:
          throw ShushuException('「${def.name}」不支持时刻起课');
      }
    });
  }

  // ---- 报数类 ----
  Widget _buildNumberInput() {
    if (def.id == 'liuyao' || def.id == 'buqua') {
      return NumberPad(
        count: 6,
        min: 0,
        max: 3,
        submitLabel: '成卦',
        hint: '自初爻起，逐爻输入三枚铜钱的背面数（0–3）。'
            '0 三字、1 一背、2 两背、3 三背。',
        onSubmit: (values) {
          final yang = <bool>[];
          final moving = <int>{};
          for (var i = 0; i < 6; i++) {
            final r = lineFromCoins(values[i]);
            yang.add(r.yang);
            if (r.moving) moving.add(i + 1);
          }
          final now = DateTime.now();
          final snap = _snap(now, _hourOf(now));
          _run(input: {
            'method': def.id,
            'datetime': _isoMinute(now, _hourOf(now)),
            'numbers': values,
          },
            () => sixYaoResult(
              cast: castSixYao(
                yangLines: yang,
                moving: moving,
                dayStem: snap.dayStemIndex,
                questionDateLabel: _dateLabel(now),
              ),
              dateLabel: _dateLabel(now),
            ),
          );
        },
      );
    }

    if (def.id == 'jinkou') {
      return NumberPad(
        count: 1,
        min: 1,
        max: 12,
        submitLabel: '起课',
        hint: '输入地分（1–12，对应子至亥）。',
        onSubmit: (values) {
          final now = DateTime.now();
          final hour = _hourOf(now);
          final snap = _snap(now, hour);
          final utc = DateTime.utc(now.year, now.month, now.day, hour * 2)
              .subtract(const Duration(hours: 8));
          _run(input: {
            'method': def.id,
            'datetime': _isoMinute(now, hour),
            'numbers': values,
          },
            () => jinKouResult(
              buildJinKou(
                dayStem: snap.dayStemIndex,
                utc: utc,
                hourBranch: hour,
                diFenBranch: values.first - 1,
              ),
              dateLabel: _dateLabel(now),
            ),
          );
        },
      );
    }

    if (def.id == 'angel_numbers') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TextLine(
            label: '反复看到的数字',
            controller: _texts['question']!,
            hint: '如 111、222、444、1111、1234、717，1–8 位',
            digits: true,
          ),
          const SizedBox(height: MjGrid.s6),
          MjPillButton(
            label: '看这个数字',
            expand: true,
            onPressed: () => _run(
              () => angelNumbers(raw: _texts['question']!.text.trim()),
            ),
          ),
        ],
      );
    }

    if (def.id == 'lingqian') {
      return NumberPad(
        count: 1,
        min: 1,
        max: 100,
        submitLabel: '抽签',
        hint: '心念专注后，输入 1–100 之间任意数作为签引。',
        onSubmit: (values) {
          final draw = drawLingQian(total: 100, seed: values.first);
          setState(() {
            _result = ShushuResult(
              kind: 'lingqian',
              title: '灵签',
              headline: '第 ${draw.number} 签 · ${draw.grade.label}',
              subtitle: draw.method,
              sections: [
                ShushuSection(
                  title: '签体',
                  rows: [
                    ShushuRow('签号', '第 ${draw.number} 签', accent: true),
                    ShushuRow('签等', draw.grade.label),
                  ],
                  note: '签文正文需联网查看；没网时可先记下签号，连上后再看。',
                ),
              ],
              disclaimer: '签筒配比为上上 10%、上吉 30%、中平 40%、下下 20%，'
                  '不是均匀分布——均匀会让上上签失去分量。',
              aiContext: draw.toJson(),
            );
          });
        },
      );
    }

    return _buildAiOnlyInput();
  }

  // ---- 出生类 ----
  void _runBirth(BirthInfo birth) {
    _lastBirth = birth;
    AppScope.read(context).rememberBirth(birth, kind: def.id);
    final now = DateTime.now();
    final state = AppScope.read(context);
    final snap = state.lunar.fromSolar(
      birth.year,
      birth.month,
      birth.day,
      birth.hour,
    );
    final utc = DateTime.utc(
      birth.year,
      birth.month,
      birth.day,
      birth.hour * 2,
    ).subtract(const Duration(hours: 8));

    _run(input: {
      'method': def.id,
      'datetime': _isoMinute(
        DateTime(birth.year, birth.month, birth.day),
        birth.hour,
      ),
      'gender': birth.gender,
      if (birth.longitude != null) 'city': birth.city ?? birth.province,
    }, () {
      switch (def.id) {
        case 'astrology':
          return westernResult(
            buildWestern(utc: utc, latitude: 30.67, longitude: birth.longitude ?? 104.07),
            dateLabel: _dateLabel(DateTime(birth.year, birth.month, birth.day)),
          );
        case 'qizheng':
        case 'qizheng-bu':
          return qiZhengResult(
            buildQiZheng(utc: utc),
            dateLabel: _dateLabel(DateTime(birth.year, birth.month, birth.day)),
          );
        case 'bazi-reverse':
          throw ShushuException('八字反推不需要完整出生信息');
        case 'heluo':
          return heluoLiShu(
            yearStem: snap.baziYearStem,
            yearBranch: snap.baziYearBranch,
            monthStem: snap.baziMonthStem,
            monthBranch: snap.baziMonthBranch,
            dayStem: snap.dayStemIndex,
            dayBranch: snap.dayBranchIndex,
            hourStem: snap.hourStemIndex,
            hourBranch: birth.hour,
            // BirthInfo.gender 全工程统一为 'male'/'female'；
            // 原先比较中文 '男' 恒为 false，导致河洛与一掌经永远按女命起算。
            male: birth.gender != 'female',
            birthLabel: _birthLabel(birth),
          );
        case 'yizhangjing':
          return yiZhangJing(
            lunarMonth: snap.lunarMonth.abs(),
            lunarDay: snap.lunarDay,
            hourBranch: birth.hour,
            male: birth.gender != 'female',
            birthLabel: _birthLabel(birth),
          );
        case 'chenggu':
          return chengGu(
            yearStem: snap.baziYearStem,
            yearBranch: snap.baziYearBranch,
            lunarMonth: snap.lunarMonth.abs(),
            lunarDay: snap.lunarDay,
            hourBranch: birth.hour,
            birthLabel: _birthLabel(birth),
          );
        case 'numerology':
          return numerology(
            date: DateTime(birth.year, birth.month, birth.day),
            label: '${birth.year}-${birth.month.toString().padLeft(2, '0')}-'
                '${birth.day.toString().padLeft(2, '0')}',
          );
        case 'kabbalah':
          return kabbalahTree(
            birth: DateTime(birth.year, birth.month, birth.day),
            name: birth.name,
            question: _texts['question']?.text.trim(),
          );
        case 'human_design':
          final o = birth.origInput;
          final local = DateTime(
            o?.year ?? birth.year,
            o?.month ?? birth.month,
            o?.day ?? birth.day,
            o?.clockHour ?? (birth.hour == 0 ? 0 : birth.hour * 2),
            o?.clockMinute ?? 0,
          );
          return humanDesignFromBirth(
            birthLocal: local,
            longitude: birth.longitude ?? 104.07,
            label: _birthLabel(birth),
          );
        case 'mayan_tzolkin':
          return mayanTzolkin(
            date: DateTime(birth.year, birth.month, birth.day),
            label: '${birth.year}-${birth.month.toString().padLeft(2, '0')}-'
                '${birth.day.toString().padLeft(2, '0')}',
          );
        case 'tieban':
          final o = birth.origInput;
          return tieBanShenShu(
            yearStem: snap.baziYearStem,
            yearBranch: snap.baziYearBranch,
            monthStem: snap.baziMonthStem,
            monthBranch: snap.baziMonthBranch,
            dayStem: snap.dayStemIndex,
            dayBranch: snap.dayBranchIndex,
            hourStem: snap.hourStemIndex,
            hourBranch: birth.hour,
            male: birth.gender != 'female',
            birthLabel: _birthLabel(birth),
            clockHour: o?.clockHour ?? (birth.hour == 0 ? 0 : birth.hour * 2),
            clockMinute: o?.clockMinute ?? 0,
            hasClock: o != null,
          );
        default:
          // 兜底：给出八字，总比空白强
          return _baziAsShushu(birth, snap, now);
      }
    });
  }

  /// 出生信息的可读标签：2018-4-6 卯时
  String _birthLabel(BirthInfo b) =>
      '${b.year}-${b.month}-${b.day} '
      '${kEarthlyBranches[fixIndex(b.hour)]}时';

  ShushuResult _baziAsShushu(BirthInfo birth, LunarSnapshot snap, DateTime now) {    final state = AppScope.read(context);
    final chart = BaziEngine.build(
      birth,
      lunar: state.lunar,
      now: now,
    );
    return ShushuResult(
      kind: 'bazi',
      title: '八字',
      headline: chart.fourPillars.join(' '),
      subtitle: '日主 ${kHeavenlyStems[fixIndex(chart.dayMaster, 10)]}'
          '（${chart.dayMasterElement}）',
      diagram: ShushuDiagram.table,
      sections: [
        ShushuSection(
          title: '四柱',
          rows: [
            for (final p in chart.pillars)
              ShushuRow(p.label, '${p.ganZhi} · ${p.tenGod.label} · ${p.naYin}'),
          ],
        ),
        ShushuSection(
          title: '强弱',
          rows: [ShushuRow('日主', chart.strengthNote)],
        ),
      ],
      disclaimer: chart.startAgeEstimated
          ? '起运岁为估算（未取精确交节时刻）。'
          : '起运岁按交节时刻精确计算。',
      aiContext: chart.toJson(),
    );
  }

  // ---- 八字时辰反推 ----
  void _runReverse(ReverseFormResult r) {
    final state = AppScope.read(context);
    _run(
      input: {
        'method': def.id,
        'datetime': '${r.year}-${r.month.toString().padLeft(2, '0')}-'
            '${r.day.toString().padLeft(2, '0')}',
        'gender': r.gender,
        'events': [
          for (final e in r.events)
            {
              'year': e.year,
              'type': e.type.name,
              if (e.label != null) 'label': e.label,
              if (e.type == ReverseEventType.custom)
                'tone': e.bad ? 'bad' : 'good',
            },
        ],
      },
      () => _reverseAsShushu(reverseHour(
        year: r.year,
        month: r.month,
        day: r.day,
        gender: r.gender,
        lunar: state.lunar,
        events: r.events,
        clues: r.clues,
      )),
    );
  }

  ShushuResult _reverseAsShushu(List<ReverseCandidate> cs) {
    final top = cs.first;
    final sameScore = cs.length > 1 && cs[1].score == top.score;
    final c = top.chart;
    return ShushuResult(
      kind: 'bazi-reverse',
      title: '八字时辰反推',
      headline: '最可能：${top.hourName}（${top.clock}）',
      subtitle: '得分 ${top.score} · 吻合 ${top.matched}/${top.totalEvents}'
          '${top.contrary > 0 ? ' · 反证 ${top.contrary}' : ''}'
          '${sameScore ? ' · 与${cs[1].hourName}同分，需结合体征再判' : ''}',
      sections: [
        ShushuSection(
          title: '十二时辰吻合度',
          rows: [
            for (final x in cs)
              ShushuRow(
                '${x.hourName} ${x.clock}',
                '得分 ${x.score} · 吻合 ${x.matched}/${x.totalEvents}'
                    '${x.contrary > 0 ? ' · 反证 ${x.contrary}' : ''}'
                    '${x.clueScore > 0 ? ' · 体征 +${x.clueScore}' : ''}',
                accent: x.hourBranch == top.hourBranch,
              ),
          ],
        ),
        ShushuSection(
          title: '首选命盘 · ${top.hourName}',
          rows: [
            for (final p in c.pillars)
              ShushuRow(p.label, '${p.ganZhi} · ${p.tenGod.label} · ${p.naYin}'),
            ShushuRow(
              '日主',
              '${kHeavenlyStems[fixIndex(c.dayMaster, 10)]}'
                  '（${c.dayMasterElement}）· ${c.strengthNote}',
            ),
            ShushuRow(
              '起运',
              '${c.startAge} 岁${c.startAgeEstimated ? '（估算）' : ''}'
                  ' · ${c.forward ? '顺排' : '逆排'}',
            ),
          ],
        ),
        ShushuSection(
          title: '命中依据',
          rows: [
            for (final h in top.hits) ShushuRow('${h.year}', h.detail),
          ],
          note: top.hits.isEmpty ? '这一时辰没有事件命中，通常可以排除。' : null,
        ),
        if (top.missed.isNotEmpty)
          ShushuSection(
            title: '未命中的事件年份',
            rows: [ShushuRow('年份', top.missed.join('、'))],
          ),
      ],
      disclaimer: '反推天然多解：得分最高只代表「与所填大事最贴合」，不是唯一正确的时辰；'
          '体征只在同分时参与排序，不作定盘依据。仅供娱乐参考。',
      aiContext: {
        'top': top.hourName,
        'score': top.score,
        'ranking': [
          for (final x in cs)
            {'hour': x.hourName, 'score': x.score, 'matched': x.matched},
        ],
      },
    );
  }

  // ---- 姓名 ----
  Widget _buildNameInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TextLine(
          label: '姓名',
          controller: _texts['name']!,
          hint: '如 张三',
        ),
        _TextLine(
          label: '姓笔画',
          controller: _texts['surname']!,
          hint: '如 张 = 11（複姓用逗号：11,4）',
          digits: true,
        ),
        _TextLine(
          label: '名笔画',
          controller: _texts['given']!,
          hint: '如 三 = 3（双名用逗号：12,4）',
          digits: true,
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: '起名盘',
          expand: true,
          onPressed: () {
            List<int> parse(String s) => s
                .split(RegExp(r'[,，\s]+'))
                .where((e) => e.isNotEmpty)
                .map((e) => int.tryParse(e) ?? 0)
                .toList();

            _run(input: {
              'method': def.id,
              'surname': parse(_texts['surname']!.text),
              'given': parse(_texts['given']!.text),
            },
              () => nameWuGe(
                surnameStrokes: parse(_texts['surname']!.text),
                givenStrokes: parse(_texts['given']!.text),
                displayName: _texts['name']!.text.trim().isEmpty
                    ? '未命名'
                    : _texts['name']!.text.trim(),
              ),
            );
          },
        ),
        const SizedBox(height: MjGrid.s6),
        const MjDisclaimer(
          '笔画必须由你填。本地不内置笔画字典——字典一旦有错字，'
          '你会拿到错误结论却无从发现；由你按自己认可的字典填，口径至少是透明的。',
        ),
      ],
    );
  }

  // ---- 文本类 ----
  Widget _buildTextInput() {
    // 八字时辰反推：网页端是独立页（出生年月日 + 人生大事 + 体征），这里同策略
    if (def.id == 'bazi-reverse') {
      return ReverseForm(onSubmit: _runReverse);
    }

    if (def.id == 'tarot') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TextLine(
            label: '问事',
            controller: _texts['question']!,
            hint: '可留空。写下具体问题，解读会更聚焦。',
            maxLines: 3,
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '牌阵',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              letterSpacing: 1.5,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final s in kTarotSpreads)
                GestureDetector(
                  onTap: () => setState(() => _spread = s),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: MjGrid.s3,
                      vertical: MjGrid.s2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      color: _spread.name == s.name
                          ? MjColors.goldBright
                          : Colors.transparent,
                      border: Border.all(
                        color: MjColors.goldLine.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      s.name,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: MjFont.caption,
                        color: _spread.name == s.name
                            ? MjColors.textOnGold
                            : MjColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s6),
          MjPillButton(
            label: '抽牌',
            expand: true,
            onPressed: () => _run(
              () => drawTarot(
                spread: _spread,
                seed: DateTime.now().microsecondsSinceEpoch,
                question: _texts['question']!.text.trim(),
              ),
            ),
          ),
        ],
      );
    }

    if (def.id == 'lenormand') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TextLine(
            label: '问事',
            controller: _texts['question']!,
            hint: '可留空',
            maxLines: 2,
          ),
          const SizedBox(height: MjGrid.s6),
          MjPillButton(
            label: '抽三张',
            expand: true,
            onPressed: () => _run(
              () => drawLenormand(
                count: 3,
                seed: DateTime.now().microsecondsSinceEpoch,
                question: _texts['question']!.text.trim(),
              ),
            ),
          ),
        ],
      );
    }

    if (def.id == 'mbti') {
      return _buildMbtiInput();
    }

    if (def.id == 'kabbalah') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TextLine(
            label: '所问（可留空）',
            controller: _texts['question']!,
            hint: '可写姓名或想问的方向',
            maxLines: 2,
          ),
          BirthForm(
            submitLabel: '排出生命之树',
            initial: widget.initialBirth ?? AppScope.read(context).lastBirth,
            onSubmit: _runBirth,
          ),
        ],
      );
    }

    if (def.id == 'geomancy') {
      return _questionThenCast(
        hint: '写下所问之事，点起卦生成十五宫盾牌',
        label: '点阵起卦',
        onCast: () => geomancyCast(
          seed: DateTime.now().microsecondsSinceEpoch,
          question: _texts['question']!.text.trim(),
        ),
      );
    }

    if (def.id == 'ogham') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TextLine(
            label: '所问之事',
            controller: _texts['question']!,
            hint: '可留空。写下具体问题再抽枝。',
            maxLines: 2,
          ),
          const SizedBox(height: MjGrid.s4),
          MjPillButton(
            label: '抽一枝启示',
            expand: true,
            onPressed: () => _run(
              () => oghamCast(
                count: 1,
                seed: DateTime.now().microsecondsSinceEpoch,
                question: _texts['question']!.text.trim(),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          MjPillButton(
            label: '抽三枝（现状 / 阻碍 / 指引）',
            expand: true,
            filled: false,
            onPressed: () => _run(
              () => oghamCast(
                count: 3,
                seed: DateTime.now().microsecondsSinceEpoch,
                question: _texts['question']!.text.trim(),
              ),
            ),
          ),
        ],
      );
    }

    if (def.id == 'iching_west') {
      return _questionThenCast(
        hint: '写下所问。将模拟三枚硬币掷六次（正面 3、反面 2）。',
        label: '投币起卦',
        onCast: () => ichingWestCast(
          seed: DateTime.now().microsecondsSinceEpoch,
          question: _texts['question']!.text.trim(),
        ),
      );
    }

    if (def.id == 'pendulum') {
      return _questionThenCast(
        hint: '请写一句能用「是 / 否」回答的问题',
        label: '静心校准 · 起摆',
        onCast: () => pendulumCast(
          question: _texts['question']!.text.trim(),
          seed: DateTime.now().microsecondsSinceEpoch,
        ),
      );
    }

    if (def.id == 'crystal_healing') {
      return _questionThenCast(
        hint: '如：焦虑失眠、工作压力、情感疗愈、行动力不足、表达卡顿',
        label: '看脉轮与水晶',
        labelField: '最想调理的主题',
        onCast: () => crystalHealing(theme: _texts['question']!.text.trim()),
      );
    }

    if (def.id == 'tasseography') {
      return _questionThenCast(
        hint: '写下杯中看到的形状，如山、桥、鸟、钥匙、船、月亮、树；可留空按三区引导',
        label: '看杯中意象',
        labelField: '杯中形状 / 关键词',
        onCast: () => tasseography(
          description: _texts['question']!.text.trim(),
          seed: DateTime.now().microsecondsSinceEpoch,
        ),
      );
    }

    if (def.id == 'cezi') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TextLine(
            label: '要测的字',
            controller: _texts['name']!,
            hint: '只填一个汉字',
          ),
          _TextLine(
            label: '所问之事',
            controller: _texts['question']!,
            hint: '这件事越具体越好',
            maxLines: 2,
          ),
          const SizedBox(height: MjGrid.s6),
          MjPillButton(
            label: '拆字起卦',
            expand: true,
            onPressed: () {
              final now = DateTime.now();
              _run(
                () => ceziCast(
                  character: _texts['name']!.text.trim(),
                  question: _texts['question']!.text.trim(),
                  hourBranch: _hourOf(now),
                ),
              );
            },
          ),
        ],
      );
    }

    if (def.id == 'jiemeng' || def.id == 'mengzhan') {
      return _questionThenCast(
        hint: '如飞翔、掉牙、水、蛇、考试、亲人、迷路……尽量写下最记得的画面',
        label: '解这场梦',
        labelField: '梦境内容或关键词',
        onCast: () {
          final now = DateTime.now();
          return jiemengCast(
            dream: _texts['question']!.text.trim(),
            hourBranch: _hourOf(now),
            at: now,
          );
        },
      );
    }

    return _buildAiOnlyInput();
  }

  Widget _questionThenCast({
    required String hint,
    required String label,
    required ShushuResult Function() onCast,
    String labelField = '所问之事',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TextLine(
          label: labelField,
          controller: _texts['question']!,
          hint: hint,
          maxLines: 4,
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: label,
          expand: true,
          onPressed: () => _run(onCast),
        ),
      ],
    );
  }

  // ---- MBTI：两套题库逐题作答 ----
  Widget _buildMbtiInput() {
    final qs = mbtiQuestions(_mbtiBank);
    final answered = _mbtiAnswers.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final b in MbtiBank.values)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: b == MbtiBank.formG ? MjGrid.s2 : 0,
                  ),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _mbtiBank = b;
                      _mbtiAnswers.clear();
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _mbtiBank == b
                              ? MjColors.goldBright
                              : MjColors.goldLine.withValues(alpha: 0.22),
                        ),
                        color: _mbtiBank == b
                            ? MjColors.goldLine.withValues(alpha: 0.10)
                            : Colors.transparent,
                      ),
                      child: Text(
                        b.label,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          color: _mbtiBank == b
                              ? MjColors.goldBright
                              : MjColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: MjGrid.s2),
        Text(
          '${_mbtiBank.note} · 凭第一直觉二选一，没有对错',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            height: 1.7,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        Text(
          '已答 $answered / ${qs.length}',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            letterSpacing: 1.2,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        for (var i = 0; i < qs.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${i + 1}. ${qs[i].q}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    height: 1.6,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                _mbtiOption(i, 0, qs[i].a),
                const SizedBox(height: 6),
                _mbtiOption(i, 1, qs[i].b),
              ],
            ),
          ),
        MjPillButton(
          label: answered == qs.length
              ? '看类型'
              : '还差 ${qs.length - answered} 题',
          expand: true,
          onPressed: answered == qs.length
              ? () => _run(() => mbtiResult(
                    scores: mbtiScoresFromAnswers(qs, [
                      for (var i = 0; i < qs.length; i++) _mbtiAnswers[i]!,
                    ]),
                    brief: const {},
                  ))
              : null,
        ),
        const SizedBox(height: MjGrid.s4),
        const MjDisclaimer(
          '题库为国内通行的改编版本（28 题简版 / 93 题完整版），'
          '不是 Myers-Briggs 官方授权题本；结果只反映偏好倾向，'
          '与能力、品德无关，仅供自我了解与文化研习。',
        ),
      ],
    );
  }

  Widget _mbtiOption(int index, int value, String text) {
    final active = _mbtiAnswers[index] == value;
    return GestureDetector(
      onTap: () => setState(() => _mbtiAnswers[index] = value),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.22),
          ),
          color: active
              ? MjColors.goldLine.withValues(alpha: 0.10)
              : Colors.transparent,
        ),
        child: Text(
          '${value == 0 ? 'A' : 'B'}　$text',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12.5,
            height: 1.6,
            color: active ? MjColors.goldBright : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }

  // ---- 双人 ----
  Widget _buildPairInput() {
    BirthInfo? a;
    BirthInfo? b;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '第一个人',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 16,
            color: MjColors.goldBright,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        BirthForm(
          submitLabel: '确定第一个',
          showName: false,
          onSubmit: (v) {
            a = v;
            setState(() {});
          },
        ),
        const SizedBox(height: MjGrid.s6),
        Text(
          '第二个人',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 16,
            color: MjColors.goldBright,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        BirthForm(
          submitLabel: '确定第二个',
          showName: false,
          onSubmit: (v) {
            b = v;
            setState(() {});
          },
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: '合盘',
          expand: true,
          onPressed: (a == null || b == null)
              ? null
              : () {
                  final state = AppScope.read(context);
                  final now = DateTime.now();
                  _run(() {
                    final ca = BaziEngine.build(a!, lunar: state.lunar, now: now);
                    final cb = BaziEngine.build(b!, lunar: state.lunar, now: now);
                    return heMing(
                      a: ca,
                      b: cb,
                      labelA: '甲方',
                      labelB: '乙方',
                    );
                  });
                },
        ),
      ],
    );
  }

  Widget _buildBaZhaiInput() {
    final last = _baZhaiBirth ?? widget.initialBirth ?? AppScope.read(context).lastBirth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '八宅先用出生年与性别算出命卦（东四命 / 西四命），再选房屋坐向。',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            height: 1.7,
            color: MjColors.textSecondary,
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        BirthForm(
          submitLabel: last == null ? '记下出生信息' : '更新出生信息',
          showName: false,
          initial: last,
          onSubmit: (b) => setState(() => _baZhaiBirth = b),
        ),
        const SizedBox(height: MjGrid.s4),
        HousePicker(
          onSubmit: (picked) {
            final b = _baZhaiBirth ?? last;
            if (b == null) {
              setState(() => _error = '请先填写出生年与性别，再选坐向。');
              return;
            }
            _run(
              input: {
                'method': 'bazhai',
                'year': b.year,
                'gender': b.gender,
                'sitting': picked.sitting,
              },
              () => baZhaiResult(
                birthYear: b.year,
                gender: b.gender,
                houseSitting: mountainToBaGua(picked.sitting),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildFaceInput() {
    final isPalm = def.id == 'shouxiang';
    final note = methodNoteOf(def.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MjNotice(
          text: isPalm
              ? '可写下掌型、三主线等特征生成本地格局盘；照片可选，仅在你点 AI 解读时上传，不存档。'
              : '可写下三停五官等特征生成本地格局盘；照片可选，仅在你点 AI 解读时上传，不存档。',
          tone: MjNoticeTone.info,
        ),
        const SizedBox(height: MjGrid.s4),
        if (def.id == 'face') ...[
          Text(
            '看相类型',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              letterSpacing: 1.5,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Row(
            children: [
              for (final k in const [('face', '面相'), ('hand', '手相')])
                Padding(
                  padding: const EdgeInsets.only(right: MjGrid.s2),
                  child: GestureDetector(
                    onTap: () => setState(() => _xiangKind = k.$1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: MjGrid.s3,
                        vertical: MjGrid.s2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        color: _xiangKind == k.$1
                            ? MjColors.goldBright
                            : Colors.transparent,
                        border: Border.all(
                          color: MjColors.goldLine.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        k.$2,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: MjFont.caption,
                          color: _xiangKind == k.$1
                              ? MjColors.textOnGold
                              : MjColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
        ],
        _TextLine(
          label: isPalm ? '手相特征' : '面相 / 手相特征',
          controller: _texts['question']!,
          hint: isPalm
              ? '如：掌厚指长、生命线深长、智慧线清'
              : '如：额头宽广、眉眼清秀、鼻梁挺直；或掌厚指长',
          maxLines: 4,
        ),
        const SizedBox(height: MjGrid.s3),
        MjPillButton(
          label: '生成格局盘',
          expand: true,
          onPressed: () {
            final kind = def.id == 'shouxiang'
                ? 'palm'
                : def.id == 'face'
                    ? (_xiangKind == 'hand' ? 'palm' : 'face')
                    : 'face';
            _run(
              () => faceChart(
                description: _texts['question']!.text.trim(),
                kind: kind,
              ),
            );
          },
        ),
        const SizedBox(height: MjGrid.s4),
        MjPillButton(
          label: _xiangImage == null ? '可选：选择照片（给 AI 细看）' : '重新选择照片',
          expand: true,
          filled: false,
          onPressed: _pickPhoto,
        ),
        if (_xiangImage != null) ...[
          const SizedBox(height: MjGrid.s3),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              base64Decode(_xiangImage!.split(',').last),
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ],
        if (note != null) ...[
          const SizedBox(height: MjGrid.s4),
          MjDisclaimer(note.detail),
        ],
      ],
    );
  }

  // ---- 纯 AI ----
  Widget _buildAiOnlyInput() {
    final isPhoto = def.input == ShushuInput.image;
    final note = methodNoteOf(def.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MjNotice(
          text: isPhoto
              ? '「${def.name}」需要一张照片，联网后由识图能力识别。'
                  '照片等比缩到最长边 1024、转 JPEG 后上传，不存档。'
              : '「${def.name}」的结论需联网由智能解读给出，本机不做规则推断——'
                  '这类问题没有可复核的算法，硬编一套规则是不诚实的。',
          tone: MjNoticeTone.info,
        ),
        if (isPhoto) ...[
          const SizedBox(height: MjGrid.s4),
          if (def.id == 'xiangtu') ...[
            Text(
              '相术类型',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                letterSpacing: 1.5,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s2),
            Row(
              children: [
                for (final k in const [('face', '面相'), ('hand', '手相')])
                  Padding(
                    padding: const EdgeInsets.only(right: MjGrid.s2),
                    child: GestureDetector(
                      onTap: () => setState(() => _xiangKind = k.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MjGrid.s3,
                          vertical: MjGrid.s2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          color: _xiangKind == k.$1
                              ? MjColors.goldBright
                              : Colors.transparent,
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          k.$2,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: MjFont.caption,
                            color: _xiangKind == k.$1
                                ? MjColors.textOnGold
                                : MjColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: MjGrid.s4),
          ],
          MjPillButton(
            label: _xiangImage == null ? '选择照片' : '重新选择照片',
            expand: true,
            filled: false,
            onPressed: _pickPhoto,
          ),
          if (_xiangImage != null) ...[
            const SizedBox(height: MjGrid.s3),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                base64Decode(_xiangImage!.split(',').last),
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: MjGrid.s2),
            TextButton(
              onPressed: () => setState(() => _xiangImage = null),
              child: Text(
                '移除照片',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  color: MjColors.goldLine,
                ),
              ),
            ),
          ],
        ],
        const SizedBox(height: MjGrid.s4),
        _TextLine(
          label: '问题 / 描述',
          controller: _texts['question']!,
          hint: note?.inputHint ??
              (isPhoto
                  ? '可留空。写明想问什么，如"看事业"、"看感情"'
                  : '尽量具体。含时间、人物、已发生的事，解读会更准。'),
          maxLines: 5,
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: '请求解读',
          expand: true,
          onPressed: () {
            final q = _texts['question']!.text.trim();
            if (isPhoto && _xiangImage == null) {
              setState(() => _error = '请先选择一张照片（JPG / PNG / WebP）');
              return;
            }
            if (!isPhoto && q.isEmpty) {
              setState(() => _error = '请先写下问题');
              return;
            }
            setState(() {
              _error = null;
              _interp.clear();
              // 服务器按 input.method 分流：xiangtu 走视觉模型，其余走文本模型
              _aiInput = {
                'method': isPhoto ? def.id : (def.serverMethod ?? def.id),
                'question': q,
                if (isPhoto) 'xiangKind': _xiangKind,
                if (isPhoto) 'image': _xiangImage,
              };
              _result = ShushuResult(
                kind: def.id,
                title: def.name,
                headline: isPhoto
                    ? (def.id == 'xiangtu'
                        ? '${_xiangKind == 'hand' ? '手相' : '面相'}识别'
                        : '${def.name} · 照片识别')
                    : '${def.name} · 待解读',
                subtitle: q.isEmpty ? '（未填问题）' : q,
                sections: const [],
                disclaimer: note?.detail ??
                    (isPhoto
                        ? '照片仅当次识别、不存档；结论仅供娱乐参考。'
                        : '本门结论需联网由智能解读给出，不提供本机排盘。'),
                aiContext: {
                  'question': q,
                  if (isPhoto) 'xiangKind': _xiangKind,
                  if (isPhoto) 'imageMethod': def.id,
                },
              );
            });
          },
        ),
      ],
    );
  }

  /// 选图：与网页端同策略——等比缩到最长边 1024，转 JPEG（质量 85）base64。
  /// 服务器 `normalizeImage` 只收 data:image/(jpeg|png|webp|gif);base64，
  /// 且 base64 长度须在 1000–5,600,000 之间。
  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      setState(() => _error = '这张图无法识别，换一张 JPG / PNG / WebP 试试');
      return;
    }
    const maxSide = 1024;
    final scale =
        math.min(1.0, maxSide / math.max(decoded.width, decoded.height));
    final out = scale < 1
        ? img.copyResize(
            decoded,
            width: (decoded.width * scale).round(),
            height: (decoded.height * scale).round(),
          )
        : decoded;
    final jpg = img.encodeJpg(out, quality: 85);
    if (!mounted) return;
    setState(() {
      _xiangImage = 'data:image/jpeg;base64,${base64Encode(jpg)}';
      _error = null;
    });
  }

  // -------------------------------------------------------------------
  // 结果
  // -------------------------------------------------------------------

  void _haptic() {
    final state = AppScope.maybeRead(context);
    if (state != null) {
      state.triggerHaptic();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _retryCast() {
    _haptic();
    final build = _lastBuild;
    if (build == null) {
      setState(() => _error = '还没有可重试的起课记录。请核对输入后再次起课。');
      return;
    }
    _run(build, input: _lastInput);
  }

  String _composeResultText(ShushuResult r) {
    final stamp = ((_aiInput['datetime'] as String?) ?? '').replaceFirst('T', ' ');
    final buf = StringBuffer()
      ..writeln('【${def.name} · 起课/排盘结果】')
      ..writeln(r.title)
      ..writeln(r.headline);
    if (r.subtitle != null && r.subtitle!.trim().isNotEmpty) {
      buf.writeln(r.subtitle);
    }
    if (stamp.isNotEmpty) buf.writeln('时刻：$stamp');
    buf.writeln();
    if (r.lines.isNotEmpty) {
      buf.writeln('装卦（上 → 初）：');
      for (final l in r.lines.reversed) {
        buf.writeln(
          '· ${l.position}爻 ${l.yang ? '阳' : '阴'}${l.moving ? ' · 动' : ''}'
          '${l.ganZhi == null ? '' : ' ${l.ganZhi}'}'
          '${l.relation == null ? '' : ' ${l.relation}'}'
          '${l.beast == null ? '' : ' ${l.beast}'}',
        );
      }
      buf.writeln();
    }
    if (r.grid.length == 9) {
      buf.writeln('九宫：');
      for (final cell in r.grid) {
        buf.writeln('· ${cell.replaceAll('\n', ' / ')}');
      }
      buf.writeln();
    }
    if (r.cards.isNotEmpty) {
      buf.writeln('牌阵：');
      for (final c in r.cards) {
        buf.writeln(
          '· ${c.position} ${c.name}${c.reversed ? '（逆）' : ''}'
          '${c.keywords.isEmpty ? '' : ' · ${c.keywords.join(' / ')}'}',
        );
      }
      buf.writeln();
    }
    for (final sec in r.sections) {
      buf.writeln(sec.title);
      for (final row in sec.rows) {
        buf.writeln('  ${row.label}：${row.value}');
      }
      if (sec.note != null && sec.note!.trim().isNotEmpty) {
        buf.writeln('  ${sec.note}');
      }
      buf.writeln();
    }
    if (r.disclaimer != null && r.disclaimer!.trim().isNotEmpty) {
      buf.writeln(r.disclaimer);
    }
    return buf.toString().trim();
  }

  Future<void> _copyResult(ShushuResult r) async {
    _haptic();
    await copyToClipboard(_composeResultText(r));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制起课/排盘结果',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _nudgeScale(int direction) async {
    final state = AppScope.maybeRead(context);
    if (state == null) return;
    _haptic();
    await state.nudgeReadingFontScale(direction);
  }

  Future<void> _toggleEyeCare() async {
    final state = AppScope.maybeRead(context);
    if (state == null) return;
    _haptic();
    await state.toggleEyeCareMode();
  }

  List<String> _followUpSuggestions() {
    final group = switch (def.category) {
      '命' || '星' => 'ming',
      '卜' => 'bu',
      '择' => 'ze',
      '相' => 'xiang',
      _ => switch (def.id) {
          'tarot' ||
          'lenormand' ||
          'rune' ||
          'dice' ||
          'lingqian' ||
          'ask' ||
          'dream' ||
          'buqua' =>
            'bu',
          'mbti' => 'xiang',
          'name' => 'ming',
          _ => 'bu',
        },
    };
    return switch (group) {
      'ming' => const [
          '这张命盘里最需要先看清的结构是什么？',
          '事业与财运的节奏该怎么安排？',
          '感情与人际上有哪些反复出现的课题？',
          '未来两三年有哪些阶段转折值得提前准备？',
        ],
      'ze' => const [
          '这个日子或时段最适合推进哪一类事情？',
          '有哪些冲煞或不宜事项需要避开？',
          '如果必须改期，优先考虑怎样的备选窗口？',
          '把宜忌整理成一份可执行的当日清单',
        ],
      'xiang' => const [
          '这些征象里最核心的性格或状态提示是什么？',
          '当前情绪与压力模式该如何调节？',
          '人际互动中我容易忽略的信号有哪些？',
          '给我三条可以马上做的自我观察练习',
        ],
      _ => const [
          '这件事最关键的成败转折点是什么？',
          '时间节点与最佳行动时机在哪里？',
          '有哪些隐藏阻力需要提前规避？',
          '如果改走备选方案，结果会怎样变化？',
        ],
    };
  }

  Widget _readerBar() {
    final state = AppScope.maybeOf(context);
    final scale = state?.readingFontScale ?? 1.0;
    final eyeCare = state?.eyeCareMode ?? false;
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '阅读字号与护眼会同步到解读卡片',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
          ),
          IconButton(
            tooltip: '缩小字号',
            onPressed: () => _nudgeScale(-1),
            icon: Icon(Icons.text_decrease_rounded,
                size: 18, color: MjColors.textSecondary),
          ),
          Text(
            '${(scale * 100).round()}%',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
          IconButton(
            tooltip: '放大字号',
            onPressed: () => _nudgeScale(1),
            icon: Icon(Icons.text_increase_rounded,
                size: 18, color: MjColors.textSecondary),
          ),
          IconButton(
            tooltip: eyeCare ? '关闭护眼' : '打开护眼',
            onPressed: _toggleEyeCare,
            icon: Icon(
              Icons.menu_book_rounded,
              size: 18,
              color: eyeCare ? MjColors.goldBright : MjColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult(ShushuResult r) {
    // 网页端所有术数共用同一个盘面视图（ShushuResultView）：
    // 一张卡 + kv/grid/table/chips/lines/text 六种区块。
    // 之前每门各写一套卡片，层级和字号都不一样，所以看着散。
    final stamp = (_aiInput['datetime'] as String?) ?? '';
    final state = AppScope.maybeOf(context);
    final scale = state?.readingFontScale ?? 1.0;
    final eyeCare = state?.eyeCareMode ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (schoolsOf(def.id).length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s3),
            child: SchoolChips(
              schools: schoolsOf(def.id),
              index: _schoolIndex,
              onChanged: (i) => setState(() => _schoolIndex = i),
            ),
          ),
        _readerBar(),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const ValueKey('shushu-copy-result'),
            onPressed: () => _copyResult(r),
            icon: const Icon(Icons.copy_all_rounded, size: 15),
            label: const Text('复制起课/排盘结果'),
            style: TextButton.styleFrom(foregroundColor: MjColors.goldBright),
          ),
        ),
        MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              MediaQuery.textScalerOf(context).scale(1) * scale,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: eyeCare ? MjColors.eyeCarePaper : Colors.transparent,
              borderRadius: BorderRadius.circular(MjRadius.inner),
            ),
            child: ShushuResultView(
              result: r,
              datetime: stamp,
              methodLabel: def.name,
            ),
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        GestureDetector(
          key: const ValueKey('shushu-open-comprehensive'),
          onTap: () {
            final b = widget.initialBirth ?? AppScope.read(context).lastBirth;
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ComprehensivePage(initialBirth: b),
              ),
            );
          },
          child: MjPaperCard(
            padding: const EdgeInsets.symmetric(
              horizontal: MjGrid.s4,
              vertical: MjGrid.s3,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.hub_outlined,
                  size: 16,
                  color: MjColors.goldBright,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '去综合页 · 多术数对照与运势全景',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '把本次起课/排盘与主盘、五行、吉日、走势线放在一起看',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: MjColors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (_datasetIdForMethod(def.id) != null) ...[
          const SizedBox(height: MjGrid.s4),
          GestureDetector(
            onTap: () {
              final dsId = _datasetIdForMethod(def.id)!;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DatasetPage(initialId: dsId),
                ),
              );
            },
            child: MjPaperCard(
              padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s4,
                vertical: MjGrid.s3,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.menu_book_rounded,
                    size: 16,
                    color: MjColors.goldBright,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '查阅本门典籍资料（数据库直连检索）',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: MjColors.goldLine,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: MjGrid.s4),
        ChartCrossNavBar(
          switchContext: ChartSwitchContext(
            currentMethodId: def.id,
            birth: _lastBirth ?? widget.initialBirth,
            moment: _lastMoment ?? widget.initialMoment,
            hourBranch: _lastHourBranch ?? widget.initialHourBranch,
            question: _texts['question']?.text.trim().isNotEmpty == true
                ? _texts['question']!.text.trim()
                : widget.initialQuestion,
          ),
        ),
        const SizedBox(height: MjGrid.s6),
        _buildAiPanel(r),
      ],
    );
  }

  Widget _buildAiPanel(ShushuResult r) {
    final state = AppScope.read(context);
    final aiText = _interp.textFor(_mode);
    final aiError = _interp.errorFor(_mode);
    final aiBusy = _interp.isBusy(_mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InterpretSessionPanel(
          mode: _mode,
          onModeChanged: _switchMode,
          system: 'standard',
          rewards: state.rewards,
          fullEnabled: methodNoteOf(def.id) != null,
          methodId: def.id,
          fullHint: '本门暂未收录完整口径资料',
          localEnabled: false,
          localHint: '本门暂未收录本地模板',
          modeHint: _mode == InterpretMode.local
              ? '本地模式不联网、不耗积分，只显示上面的盘面与口径。'
              : _mode == InterpretMode.quick
                  ? '快速：结合盘面事实充实解读（不少于 1000 字），约 1–1.5 分钟，消耗 ${_costLabel(InterpretMode.quick, state.rewards)}。'
                  : '完整：结合全量资料分章深入（不少于 5000 字），约 3分半–5分半，消耗 ${_costLabel(InterpretMode.full, state.rewards)}。',
          afterPickerGap: MjGrid.s4,
          error: aiError == null
              ? null
              : '$aiError\n可点下方「重试 · 不扣积分」再请求一次；若提示未登录，先完成登录再解读。',
          errorAction: aiError == null
              ? null
              : state.isLoggedIn
                  ? () {
                      _haptic();
                      _interpret();
                    }
                  : () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AuthPage()),
                      ),
          errorActionLabel: aiError == null
              ? null
              : (state.isLoggedIn ? '重试解读' : '去登录'),
          busy: aiBusy,
          progress: _interp.progressFor(_mode),
          progressLabel: '${def.name} · AI 解读生成中',
          text: aiText,
          resultTitle: '${def.name} · ${_mode.label}',
          startLabel: _mode == InterpretMode.local
              ? '已在上方显示'
              : interpretStartButtonLabel(
                  _mode,
                  retry: aiError != null,
                  costLabel: _costLabel(_mode, state.rewards),
                ),
          startFilled: _mode != InterpretMode.local,
          startEnabled: _mode != InterpretMode.local,
          onStart: () => _interpret(),
          followUp: (!aiBusy &&
                  aiText != null &&
                  aiText.trim().isNotEmpty &&
                  _mode != InterpretMode.local)
              ? FollowUpPanel(
                  key: ValueKey(
                    'shushu-followup-${def.id}-${_mode.key}-${aiText.hashCode}',
                  ),
                  title: '${def.id == 'xiangtu' ? '手相面相' : def.name} · 继续追问',
                  subtitle: def.input == ShushuInput.image
                      ? '结合刚才照片中识别出的特征与结论继续提问（无需重传照片）'
                      : '针对上面的解读接着提问，自动携带本门盘面与对话上下文',
                  suggestions: _followUpSuggestions(),
                  baseMessages: [
                    {
                      'role': 'user',
                      'content':
                          (_texts['question']?.text.trim().isNotEmpty ?? false)
                              ? _texts['question']!.text.trim()
                              : '请解读这张盘面：先说结构特点，再给可执行的建议。',
                    },
                    {'role': 'assistant', 'content': aiText},
                  ],
                  onAsk: (question, history, {required requestId, onProgress}) {
                    final st = AppScope.read(context);
                    final wasPhoto = _aiInput.containsKey('image');
                    final followInput = Map<String, dynamic>.from(
                      _aiInput.isEmpty ? {'method': r.kind} : _aiInput,
                    )..remove('image');
                    return _ai.interpretShushu(
                      token: st.token ?? '',
                      input: followInput,
                      messages: [
                        for (final m in history)
                          (role: m['role'] ?? 'user', content: m['content'] ?? ''),
                      ],
                      facts: factsOfResult(r),
                      mode: _mode,
                      modelId: wasPhoto ? null : st.selectedModelId?.toString(),
                      followUp: true,
                      requestId: requestId,
                      onProgress: onProgress,
                    );
                  },
                  onTurnCompleted: (q, ans, modelId) {
                    AiHistoryStore.add(
                      method: 'shushu:${def.id}',
                      title: '${def.name} · 追问',
                      mode: _mode.key,
                      text: '问：$q\n\n$ans',
                      model: modelId,
                      scope: _historyScope(),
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

/// 当前钟点 → 时辰地支
int _hourOf(DateTime t) => t.hour == 23 ? 0 : ((t.hour + 1) ~/ 2) % 12;

/// 传给服务端的时刻：`2026-12-13T14:00`（到分钟即可，术数用不到秒）
String _isoMinute(DateTime date, int hourBranch) {
  final hh = (hourBranch * 2) % 24;
  final d = DateTime(date.year, date.month, date.day, hh);
  return d.toIso8601String().substring(0, 16);
}

/// 把本地盘面压成一段事实文本（走 refsText），
/// 让模型解释屏幕上这张盘，而不是它自己重算出的另一张。
String factsOfResult(ShushuResult r) {
  final b = StringBuffer()
    ..writeln('【本地已算出的盘面】')
    ..writeln('${r.title}：${r.headline}');
  if (r.subtitle != null) b.writeln(r.subtitle);
  for (final sec in r.sections) {
    b.writeln('· ${sec.title}');
    for (final row in sec.rows) {
      b.writeln('  - ${row.label}：${row.value}');
    }
  }
  return b.toString();
}

/// 单行文本输入
class _TextLine extends StatelessWidget {
  const _TextLine({
    required this.label,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.digits = false,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final bool digits;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              letterSpacing: 1.5,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          TextField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: digits ? TextInputType.number : TextInputType.text,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.body,
              height: 1.6,
              color: MjColors.textPrimary,
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              hintStyle: TextStyle(color: MjColors.textMuted),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x33)),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: MjColors.goldLine),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 某种 AI 解读模式的积分消耗（服务端 /rewards 定价；拿不到时用默认价）。
String _costLabel(InterpretMode m, MjRewards? rw) {
  if (m == InterpretMode.local) return '免费';
  final v = m == InterpretMode.quick ? (rw?.quick ?? 20) : (rw?.full ?? 50);
  final t = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  return '$t 分';
}

String? _datasetIdForMethod(String id) => switch (id) {
      'tarot' => 'tarot',
      'lenormand' => 'lenormand',
      'astrology' => 'western_astro',
      'rune' || 'runes' => 'runes',
      'numerology' || 'kabbalah' => 'numerology',
      'dice' || 'astro_dice' => 'astro_dice',
      'qimen' => 'qimen',
      'liuyao' => 'liuyao',
      'meihua' => 'meihua',
      'huangli' || 'zeji' => 'zeji',
      'huangji' => 'huangji',
      'xiangshu' || 'xiangtu' || 'face' || 'mianxiang' || 'shouxiang' => 'face',
      _ => null,
    };
