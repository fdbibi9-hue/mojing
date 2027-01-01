import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import 'interpret_result.dart';
import 'surface.dart' show MjPillButton;
import '../state/copy_text.dart';

/// 一次追问的调用回调。
/// [history] 为按时间顺序排列的完整多轮消息（含首轮 user 提问、assistant 首解全文、
/// 之前各轮成功的追问与回答，以及本次的 user 问题），服务端据此保持上下文连续。
typedef FollowUpAskCallback = Future<InterpretResult> Function(
  String question,
  List<Map<String, String>> history, {
  required String requestId,
  AiProgressCallback? onProgress,
});

class _FollowUpTurn {
  _FollowUpTurn({
    required this.question,
    required this.reqId,
  });

  final String question;
  final String reqId;
  String answer = '';
  String? modelId;
  String? error;
  bool busy = false;
  AiProgress? progress;
}

/// 通用「输出完成后继续追问」面板。
///
/// 放在解读结果卡片正下方使用：首解原文保持干净不被改写，追问按多轮对话逐轮展示，
/// 支持一键推荐问题、多行输入、连续追问、失败重试（复用同一 requestId 去重积分）。
class FollowUpPanel extends StatefulWidget {
  const FollowUpPanel({
    super.key,
    required this.baseMessages,
    required this.onAsk,
    this.title = '继续追问',
    this.subtitle = '针对上面的解读接着提问，自动携带原盘面与对话上下文',
    this.suggestions = const [
      '重点讲讲我的事业与财运节奏',
      '感情与人际相处方面有什么建议？',
      '近期有哪些关键节点需要把握？',
      '把上面的建议整理成具体行动清单',
    ],
    this.costHint = '追问按快速解读标准计积分 · 同一轮重试不重复扣分',
    this.hintText = '针对上面的解读继续追问…',
    this.onTurnCompleted,
    this.suggestionCategories = const {},
    this.extraSuggestions = const [
      '健康与作息方面需要注意什么？',
      '学业或技能提升有哪些方向？',
      '家庭关系中我该如何更好沟通？',
      '今年整体运势的主旋律是什么？',
    ],
    this.prefillText,
    this.prefillNonce = 0,
  });

  /// 首轮上下文：`[{role:'user', content: 首问}, {role:'assistant', content: 首解全文}]`
  final List<Map<String, String>> baseMessages;

  /// 执行一次追问请求（由各解读页传入对应的 AiApi 方法闭包）。
  final FollowUpAskCallback onAsk;

  final String title;
  final String subtitle;
  final List<String> suggestions;
  final String costHint;
  final String hintText;

  /// 某轮追问成功完成后回调（供页面写入本地 AI 历史记录）。
  final void Function(String question, String answer, String? modelId)? onTurnCompleted;

  /// 可选的场景分类推荐；为空时使用内置分类。点选后直接发送。
  final Map<String, List<String>> suggestionCategories;

  /// 折叠区里的更多快捷追问；点选后直接发送。
  final List<String> extraSuggestions;

  /// 外部预填追问草稿（如「针对此宫位提问」）；配合 [prefillNonce] 触发聚焦。
  final String? prefillText;

  /// 预填序号。变化时把 [prefillText] 写入输入框并聚焦，不自动发送。
  final int prefillNonce;

  @override
  State<FollowUpPanel> createState() => _FollowUpPanelState();
}

class _FollowUpPanelState extends State<FollowUpPanel> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  final List<_FollowUpTurn> _turns = <_FollowUpTurn>[];
  bool _moreOpen = false;
  String? _category;

  bool get _anyBusy => _turns.any((t) => t.busy);

  int get _completedTurns => _turns
      .where((t) => t.answer.trim().isNotEmpty && t.error == null && !t.busy)
      .length;

  Map<String, List<String>> get _categories {
    if (widget.suggestionCategories.isNotEmpty) {
      return widget.suggestionCategories;
    }
    return const {
      '事业财运': ['重点讲讲我的事业与财运节奏', '近期求财要注意哪些坑？'],
      '感情人际': ['感情与人际相处方面有什么建议？', '我该如何改善身边的合作关系？'],
      '行动建议': ['近期有哪些关键节点需要把握？', '把上面的建议整理成具体行动清单'],
    };
  }

  @override
  void didUpdateWidget(covariant FollowUpPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.prefillNonce != oldWidget.prefillNonce) {
      _applyPrefill();
    }
  }

  void _applyPrefill() {
    final text = widget.prefillText?.trim() ?? '';
    if (text.isEmpty) return;
    _ctrl.text = text;
    _ctrl.selection = TextSelection.collapsed(offset: text.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.prefillNonce != 0) {
      _applyPrefill();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 构造发到服务端的历史：只携带已成功完成的轮次，避免失败/空回答污染 assistant 角色序列。
  List<Map<String, String>> _historyUpTo(int targetIndex) {
    final out = <Map<String, String>>[
      for (final m in widget.baseMessages)
        {'role': '${m['role'] ?? 'user'}', 'content': '${m['content'] ?? ''}'},
    ];
    for (var i = 0; i < targetIndex && i < _turns.length; i++) {
      final t = _turns[i];
      if (t.answer.trim().isNotEmpty && t.error == null) {
        out.add({'role': 'user', 'content': t.question});
        out.add({'role': 'assistant', 'content': t.answer});
      }
    }
    return out;
  }

  void _haptic({bool medium = false}) {
    AppScope.maybeRead(context)?.triggerHaptic(medium: medium);
  }

  Future<void> _submit([String? preset]) async {
    if (_anyBusy) return;
    final q = (preset ?? _ctrl.text).trim();
    if (q.isEmpty) return;
    _haptic();
    if (preset == null) _ctrl.clear();
    final idx = _turns.length;
    final turn = _FollowUpTurn(question: q, reqId: newRequestId())..busy = true;
    setState(() => _turns.add(turn));
    await _runTurn(idx, addQuestionToHistory: true);
  }

  Future<void> _retry(int idx) async {
    if (_anyBusy || idx < 0 || idx >= _turns.length) return;
    _haptic();
    setState(() {
      _turns[idx].busy = true;
      _turns[idx].error = null;
      _turns[idx].answer = '';
      _turns[idx].progress = null;
    });
    await _runTurn(idx, addQuestionToHistory: true);
  }

  String _composeFullQa() {
    final buf = StringBuffer('# 解读问答\n\n');
    String? firstAsk;
    String? firstAnswer;
    for (final m in widget.baseMessages) {
      final role = '${m['role'] ?? ''}';
      final content = '${m['content'] ?? ''}'.trim();
      if (content.isEmpty) continue;
      if (role == 'assistant') {
        firstAnswer = content;
      } else {
        firstAsk ??= content;
      }
    }
    if (firstAsk != null) {
      buf.writeln('## 首问');
      buf.writeln();
      buf.writeln(firstAsk);
      buf.writeln();
    }
    if (firstAnswer != null) {
      buf.writeln('## 首解');
      buf.writeln();
      buf.writeln(firstAnswer);
      buf.writeln();
    }
    var n = 0;
    for (final t in _turns) {
      if (t.answer.trim().isEmpty || t.error != null) continue;
      n++;
      buf.writeln('## 追问 $n');
      buf.writeln();
      buf.writeln('**问：** ${t.question}');
      buf.writeln();
      buf.writeln(t.answer.trim());
      buf.writeln();
    }
    return buf.toString().trim();
  }

  Future<void> _copyFullQa() async {
    _haptic();
    await copyToClipboard(_composeFullQa());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制完整问答',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _runTurn(int idx, {required bool addQuestionToHistory}) async {
    final turn = _turns[idx];
    final history = _historyUpTo(idx);
    if (addQuestionToHistory) {
      history.add({'role': 'user', 'content': turn.question});
    }
    var doneText = '';
    String? modelId;
    try {
      final res = await widget.onAsk(
        turn.question,
        history,
        requestId: turn.reqId,
        onProgress: (p) {
          if (mounted && turn.busy) {
            setState(() => turn.progress = p);
          }
        },
      );
      if (!mounted) return;
      setState(() {
        turn.busy = false;
        if (res.ok) {
          turn.answer = res.text;
          turn.modelId = res.modelId;
          turn.error = null;
          doneText = res.text;
          modelId = res.modelId;
        } else {
          turn.error = res.error ?? '追问暂时未完成，请点击重试。';
        }
      });
      if (doneText.isNotEmpty) {
        _haptic(medium: true);
        widget.onTurnCompleted?.call(turn.question, doneText, modelId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        turn.busy = false;
        turn.error = friendlyAiError(e, fallback: '追问暂时繁忙，请点击重试。');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('followup-panel'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner + 4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            MjColors.inkRaised.withValues(alpha: 0.55),
            MjColors.inkCard.withValues(alpha: 0.68),
          ],
        ),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 3,
                  height: 30,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [MjColors.goldBright, MjColors.goldLine],
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.subtitle,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          height: 1.5,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: MjColors.goldLine.withValues(alpha: 0.14),
          ),
          if (_completedTurns >= 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('followup-copy-qa'),
                  onPressed: _copyFullQa,
                  icon: const Icon(Icons.copy_all_rounded, size: 15),
                  label: const Text('复制完整问答（含首解与全部追问）'),
                  style: TextButton.styleFrom(
                    foregroundColor: MjColors.goldBright,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: MjColors.goldLine.withValues(alpha: 0.32),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // 快捷追问推荐胶囊
          if (widget.suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: Wrap(
                spacing: MjGrid.s2,
                runSpacing: MjGrid.s2,
                children: [
                  for (var i = 0; i < widget.suggestions.length; i++)
                    _suggestionChip(
                      key: ValueKey('followup-suggestion-$i'),
                      label: widget.suggestions[i],
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  key: const ValueKey('followup-more-toggle'),
                  onTap: () => setState(() => _moreOpen = !_moreOpen),
                  child: Row(
                    children: [
                      Text(
                        _moreOpen ? '收起更多追问' : '更多快捷追问',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.textSecondary,
                        ),
                      ),
                      Icon(
                        _moreOpen ? Icons.expand_less : Icons.expand_more,
                        size: 16,
                        color: MjColors.textMuted,
                      ),
                    ],
                  ),
                ),
                if (_moreOpen) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final name in _categories.keys)
                        GestureDetector(
                          onTap: () => setState(() {
                            _category = _category == name ? null : name;
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: _category == name
                                  ? MjColors.goldBright.withValues(alpha: 0.16)
                                  : MjColors.goldBright.withValues(alpha: 0.04),
                              border: Border.all(
                                color: MjColors.goldLine.withValues(
                                  alpha: _category == name ? 0.5 : 0.22,
                                ),
                              ),
                            ),
                            child: Text(
                              name,
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 11,
                                color: _category == name
                                    ? MjColors.goldBright
                                    : MjColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: MjGrid.s2,
                    runSpacing: MjGrid.s2,
                    children: [
                      for (final q in _visibleExtraQuestions)
                        _suggestionChip(label: q),
                    ],
                  ),
                ],
              ],
            ),
          ),
          // 已产生的多轮追问对话
          for (var i = 0; i < _turns.length; i++) ...[
            const SizedBox(height: MjGrid.s3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MjGrid.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _QuestionBubble(question: _turns[i].question),
                  const SizedBox(height: MjGrid.s2),
                  if (_turns[i].busy)
                    InterpretProgressCard(
                      progress: _turns[i].progress,
                      mode: InterpretMode.quick,
                      followUp: true,
                      label: '追问 ${i + 1} · AI 正在结合上下文回答',
                    )
                  else if (_turns[i].error != null)
                    _RetryNotice(
                      text: _turns[i].error!,
                      onRetry: () => _retry(i),
                    )
                  else ...[
                    InterpretResultCard(
                      key: ValueKey('followup-answer-card-$i'),
                      title: '追问 ${i + 1} 的回答',
                      text: _turns[i].answer,
                    ),
                    if (_turns[i].modelId != null &&
                        _turns[i].modelId!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text(
                          '模型：${_turns[i].modelId}',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
          // 输入区
          Padding(
            padding: const EdgeInsets.fromLTRB(12, MjGrid.s3, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('followup-input'),
                    controller: _ctrl,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 3,
                    enabled: !_anyBusy,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submit(),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13,
                      color: MjColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: widget.hintText,
                      hintStyle: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        color: MjColors.textMuted,
                      ),
                      filled: true,
                      fillColor: MjColors.goldBright.withValues(alpha: 0.03),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: MjColors.goldLine.withValues(alpha: 0.25),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: MjColors.goldLine.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: MjGrid.s2),
                MjPillButton(
                  key: const ValueKey('followup-send-button'),
                  label: _anyBusy ? '回答中…' : '追问',
                  icon: Icons.auto_awesome_rounded,
                  onPressed: _anyBusy ? null : () => _submit(),
                ),
              ],
            ),
          ),
          if (_anyBusy)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Text(
                '正在结合首解与前文继续推演，请稍候…',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: MjColors.textMuted,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Text(
              widget.costHint,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<String> get _visibleExtraQuestions {
    if (_category != null) {
      return _categories[_category] ?? const [];
    }
    return widget.extraSuggestions;
  }

  Widget _suggestionChip({Key? key, required String label}) {
    return GestureDetector(
      key: key,
      onTap: _anyBusy ? null : () => _submit(label),
      onLongPress: _anyBusy
          ? null
          : () {
              _ctrl.text = label;
              _ctrl.selection = TextSelection.collapsed(offset: label.length);
            },
      child: Opacity(
        opacity: _anyBusy ? 0.45 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: MjColors.goldBright.withValues(alpha: 0.06),
            border: Border.all(
              color: MjColors.goldLine.withValues(alpha: 0.3),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.goldBright,
            ),
          ),
        ),
      ),
    );
  }
}

class _RetryNotice extends StatelessWidget {
  const _RetryNotice({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: MjColors.amber.withValues(alpha: 0.08),
        border: Border.all(color: MjColors.amber.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            text,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.5,
              color: MjColors.amber,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: MjColors.goldBright,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: MjColors.goldLine.withValues(alpha: 0.4),
                  ),
                ),
              ),
              child: const Text('重试 · 不重复扣分'),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble({required this.question});

  final String question;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: MjColors.goldBright.withValues(alpha: 0.09),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.32),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              color: MjColors.goldBright.withValues(alpha: 0.2),
            ),
            child: Text(
              '问',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              question,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.55,
                fontWeight: FontWeight.w500,
                color: MjColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
