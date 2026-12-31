import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../remote/ai_api.dart';
import '../state/app_state.dart';
import '../state/ux_copy.dart';

/// 解读三档的独立缓存：本地 / 快速 / 完整各自保留结果、错误与请求号，
/// 切换档位不会覆盖或重复扣费，也不会再弹出额外的顶层小窗。
class InterpretCache {
  final Map<InterpretMode, String> _texts = {};
  final Map<InterpretMode, String> _errors = {};
  final Map<InterpretMode, String> _reqIds = {};
  final Map<InterpretMode, AiProgress> _progress = {};
  final Set<InterpretMode> _busy = {};

  String? textFor(InterpretMode m) => _texts[m];
  String? errorFor(InterpretMode m) => _errors[m];
  AiProgress? progressFor(InterpretMode m) => _progress[m];
  bool isBusy(InterpretMode m) => _busy.contains(m);

  void clear() {
    _texts.clear();
    _errors.clear();
    _reqIds.clear();
    _progress.clear();
    _busy.clear();
  }

  void setProgress(InterpretMode m, AiProgress progress) {
    if (_busy.contains(m)) _progress[m] = progress;
  }

  void setBusy(InterpretMode m, bool busy) {
    if (busy) {
      _busy.add(m);
    } else {
      _busy.remove(m);
    }
  }

  void setError(InterpretMode m, String? error) {
    if (error == null) {
      _errors.remove(m);
    } else {
      _errors[m] = error;
    }
  }

  void setSuccess(InterpretMode m, String text) {
    _texts[m] = text;
    _errors.remove(m);
  }

  /// 同一档位重试复用 requestId（服务端去重，不重复扣积分）。
  String requestIdFor(InterpretMode m, String Function() create) =>
      _reqIds.putIfAbsent(m, create);

  void clearRequestId(InterpretMode m) => _reqIds.remove(m);

  /// 只有当前仍在生效的那次请求才允许收尾：防止旧盘面/旧切档的请求
  /// 晚到后把新请求的加载状态误关掉。成功时清掉请求号，失败保留供重试去重。
  void finish(InterpretMode m, String reqId, {bool success = false}) {
    if (_reqIds[m] != reqId) return;
    _busy.remove(m);
    _progress.remove(m);
    if (success) _reqIds.remove(m);
  }
}

/// AI 解读进度卡片：墨金进度条 + 阶段文案 + 已等待 / 预计剩余时间。
class InterpretProgressCard extends StatelessWidget {
  const InterpretProgressCard({
    super.key,
    required this.progress,
    this.mode = InterpretMode.quick,
    this.label = 'AI 解读生成中',
    this.followUp = false,
  });

  final AiProgress? progress;
  final InterpretMode mode;
  final String label;
  final bool followUp;

  @override
  Widget build(BuildContext context) {
    final p = progress ??
        AiProgress(
          fraction: 0.04,
          etaSeconds: followUp ? 45 : (mode == InterpretMode.full ? 260 : 75),
          elapsedSeconds: 0,
          stage: '正在连接模型…',
        );
    final fraction = p.fraction.clamp(0.0, 1.0).toDouble();
    final percent = (fraction * 100).round();
    final etaText = interpretEtaRangeText(
      full: mode == InterpretMode.full,
      etaSeconds: p.etaSeconds,
      elapsedSeconds: p.elapsedSeconds,
      chars: p.chars,
      followUp: followUp,
    );

    return Container(
      key: const ValueKey('interpret-progress-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner + 4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            MjColors.inkRaised.withValues(alpha: 0.56),
            MjColors.inkCard.withValues(alpha: 0.68),
          ],
        ),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 20,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [MjColors.goldBright, MjColors.goldLine],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 13.5,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: const ValueKey('interpret-eta'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.32),
                  ),
                  color: MjColors.goldBright.withValues(alpha: 0.06),
                ),
                child: Text(
                  etaText,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              key: const ValueKey('interpret-progress-bar'),
              value: fraction,
              minHeight: 7,
              backgroundColor: MjColors.goldLine.withValues(alpha: 0.14),
              valueColor: AlwaysStoppedAnimation<Color>(MjColors.goldBright),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  p.stage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '已等待 ${p.elapsedSeconds} 秒 · $percent%',
                key: const ValueKey('interpret-progress-detail'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            mode == InterpretMode.full
                ? MjUxCopy.interpretFullWait
                : MjUxCopy.interpretQuickWait,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              height: 1.45,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// 解读长文中的一个章节。
class InterpretChapter {
  const InterpretChapter({
    required this.title,
    required this.body,
    required this.start,
  });

  final String title;
  final String body;
  final int start;
}

final RegExp _chapterHeading = RegExp(
  r'^(?:#{1,3}\s+\S.*|[一二三四五六七八九十百]+[、.．]\s*\S.*|第[一二三四五六七八九十0-9]+[章节部分篇回]\s*.*|【[^】]{1,40}】.*)$',
);

/// 从解读长文解析章节。不足 2 个标题时返回空列表（不展示目录）。
List<InterpretChapter> parseInterpretChapters(String text) {
  final lines = text.split('\n');
  final heads = <({int line, int offset, String title})>[];
  var offset = 0;
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty && _chapterHeading.hasMatch(trimmed)) {
      heads.add((line: i, offset: offset, title: _cleanHeading(trimmed)));
    }
    offset += raw.length + (i == lines.length - 1 ? 0 : 1);
  }
  if (heads.length < 2) return const [];
  final chapters = <InterpretChapter>[];
  if (heads.first.line > 0) {
    final preface = lines.sublist(0, heads.first.line).join('\n').trim();
    if (preface.isNotEmpty) {
      chapters.add(InterpretChapter(title: '开篇', body: preface, start: 0));
    }
  }
  for (var i = 0; i < heads.length; i++) {
    final startLine = heads[i].line;
    final endLine = i + 1 < heads.length ? heads[i + 1].line : lines.length;
    final body = lines.sublist(startLine, endLine).join('\n').trim();
    chapters.add(
      InterpretChapter(title: heads[i].title, body: body, start: heads[i].offset),
    );
  }
  return chapters;
}

String _cleanHeading(String raw) {
  var t = raw.trim();
  t = t.replaceFirst(RegExp(r'^#{1,3}\s+'), '');
  return t;
}

int interpretCharCount(String text) =>
    text.replaceAll(RegExp(r'\s+'), '').length;

String interpretReadingStats(String text) {
  final n = interpretCharCount(text);
  final minutes = n <= 0 ? 1 : ((n / 480).ceil()).clamp(1, 999);
  final grouped = n.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return '$grouped 字 · 约 $minutes 分钟';
}

/// 统一的 AI 解读结果卡片：正文可选（长按选择片段复制），右上角一键复制全文。
class InterpretResultCard extends StatefulWidget {
  const InterpretResultCard({
    super.key,
    required this.title,
    required this.text,
  });

  final String title;
  final String text;

  @override
  State<InterpretResultCard> createState() => _InterpretResultCardState();
}

class _InterpretResultCardState extends State<InterpretResultCard> {
  final TextEditingController _searchCtrl = TextEditingController();
  final GlobalKey _cardTopKey = GlobalKey();
  final Map<int, GlobalKey> _chapterKeys = {};
  bool _tocOpen = false;
  bool _searchOpen = false;
  int? _chapterFilter;
  double _localScale = 1.0;
  bool _localEyeCare = false;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<InterpretChapter> get _chapters => parseInterpretChapters(widget.text);

  double _scaleOf(AppState? state) => state?.readingFontScale ?? _localScale;

  bool _eyeCareOf(AppState? state) => state?.eyeCareMode ?? _localEyeCare;

  Future<void> _nudgeScale(int direction) async {
    final state = AppScope.maybeRead(context);
    if (state != null) {
      state.triggerHaptic();
      await state.nudgeReadingFontScale(direction);
      return;
    }
    const scales = AppState.readingFontScales;
    final i = scales.indexOf(_localScale);
    final idx = ((i < 0 ? 1 : i) + (direction >= 0 ? 1 : -1))
        .clamp(0, scales.length - 1);
    setState(() => _localScale = scales[idx]);
  }

  Future<void> _toggleEyeCare() async {
    final state = AppScope.maybeRead(context);
    if (state != null) {
      state.triggerHaptic();
      await state.toggleEyeCareMode();
      return;
    }
    setState(() => _localEyeCare = !_localEyeCare);
  }

  Future<void> _copyAll() async {
    AppScope.maybeRead(context)?.triggerHaptic();
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制解读全文',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _copyChapter(String body) async {
    AppScope.maybeRead(context)?.triggerHaptic();
    await Clipboard.setData(ClipboardData(text: body));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            '已复制本章内容',
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
          ),
          duration: Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _backToTop() {
    AppScope.maybeRead(context)?.triggerHaptic();
    final ctx = _cardTopKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 280),
      alignment: 0.0,
      curve: Curves.easeOutCubic,
    );
  }

  void _jumpToChapter(int index) {
    setState(() {
      _chapterFilter = index;
      _tocOpen = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _chapterKeys[index];
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          alignment: 0.08,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.maybeOf(context);
    final scale = _scaleOf(state);
    final eyeCare = _eyeCareOf(state);
    final chapters = _chapters;
    final bodyColor = eyeCare ? MjColors.eyeCareInk : MjColors.textPrimary;
    final paper = eyeCare ? MjColors.eyeCarePaper : null;
    final fontSize = 13.5 * scale;

    return RepaintBoundary(
      child: KeyedSubtree(
      key: _cardTopKey,
      child: Container(
      key: const ValueKey('interpret-result-card'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner + 4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            MjColors.inkRaised.withValues(alpha: 0.62),
            MjColors.inkCard.withValues(alpha: 0.72),
          ],
        ),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 28,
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
                        'AI 解读',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 9.5,
                          letterSpacing: 1.6,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 14.5,
                          color: MjColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  key: const ValueKey('interpret-copy-all'),
                  onPressed: _copyAll,
                  icon: const Icon(Icons.copy_all_rounded, size: 15),
                  label: const Text('一键复制'),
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
              ],
            ),
          ),
          _readerToolbar(scale: scale, eyeCare: eyeCare),
          if (_searchOpen) _searchBar(),
          if (chapters.length >= 2) _tocPanel(chapters),
          Divider(
            height: 1,
            thickness: 1,
            color: MjColors.goldLine.withValues(alpha: 0.14),
          ),
          ColoredBox(
            color: paper ?? Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: _body(
                chapters: chapters,
                fontSize: fontSize,
                color: bodyColor,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                Icon(
                  Icons.text_fields_rounded,
                  size: 12,
                  color: MjColors.textMuted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '长按正文可选择任意片段复制',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
                if (interpretCharCount(widget.text) >= 600 ||
                    chapters.length >= 2)
                  TextButton(
                    key: const ValueKey('interpret-back-to-top'),
                    onPressed: _backToTop,
                    style: TextButton.styleFrom(
                      foregroundColor: MjColors.goldBright,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: MjColors.goldLine.withValues(alpha: 0.32),
                        ),
                      ),
                    ),
                    child: const Text('回到开头'),
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }

  Widget _readerToolbar({required double scale, required bool eyeCare}) {
    Widget tool({
      required IconData icon,
      required String tip,
      required VoidCallback onTap,
      bool active = false,
      Key? key,
    }) {
      return Semantics(
        button: true,
        label: tip,
        child: Tooltip(
          message: tip,
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Icon(
                icon,
                size: 16,
                color: active ? MjColors.goldBright : MjColors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 10, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              interpretReadingStats(widget.text),
              key: const ValueKey('interpret-reading-stats'),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
          ),
          tool(
            icon: Icons.text_decrease_rounded,
            tip: '缩小字号',
            onTap: () => _nudgeScale(-1),
          ),
          Text(
            '${(scale * 100).round()}%',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              color: MjColors.textMuted,
            ),
          ),
          tool(
            icon: Icons.text_increase_rounded,
            tip: '放大字号',
            onTap: () => _nudgeScale(1),
          ),
          tool(
            icon: Icons.menu_book_rounded,
            tip: eyeCare ? '关闭护眼暖纸' : '护眼暖纸',
            active: eyeCare,
            onTap: _toggleEyeCare,
          ),
          tool(
            key: const ValueKey('interpret-search-toggle'),
            icon: Icons.search_rounded,
            tip: '检索正文',
            active: _searchOpen,
            onTap: () => setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _query = '';
                _searchCtrl.clear();
              }
            }),
          ),
        ],
      ),
    );
  }

  Widget _searchBar() {
    final matches = _query.isEmpty ? 0 : _countMatches(widget.text, _query);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('interpret-search-input'),
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.trim()),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                color: MjColors.textPrimary,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: '检索解读关键词',
                hintStyle: TextStyle(color: MjColors.textMuted, fontSize: 12.5),
                filled: true,
                fillColor: MjColors.goldBright.withValues(alpha: 0.04),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: MjColors.goldLine.withValues(alpha: 0.22),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: MjColors.goldLine),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _query.isEmpty ? '' : '$matches 处',
            key: const ValueKey('interpret-search-count'),
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.goldBright,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tocPanel(List<InterpretChapter> chapters) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const ValueKey('interpret-toc-toggle'),
            onTap: () => setState(() => _tocOpen = !_tocOpen),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.24),
                ),
                color: MjColors.goldBright.withValues(alpha: 0.05),
              ),
              child: Row(
                children: [
                  Icon(Icons.list_alt_rounded,
                      size: 15, color: MjColors.goldBright),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '章节目录 · ${chapters.length} 节',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ),
                  Icon(
                    _tocOpen ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: MjColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_tocOpen) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _tocChip('全文', selected: _chapterFilter == null, onTap: () {
                  setState(() => _chapterFilter = null);
                }),
                for (var i = 0; i < chapters.length; i++)
                  _tocChip(
                    chapters[i].title,
                    selected: _chapterFilter == i,
                    onTap: () => _jumpToChapter(i),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _tocChip(String label, {required bool selected, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected
              ? MjColors.goldBright.withValues(alpha: 0.16)
              : MjColors.goldBright.withValues(alpha: 0.04),
          border: Border.all(
            color: selected
                ? MjColors.goldLine.withValues(alpha: 0.5)
                : MjColors.goldLine.withValues(alpha: 0.22),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            color: selected ? MjColors.goldBright : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _body({
    required List<InterpretChapter> chapters,
    required double fontSize,
    required Color color,
  }) {
    final style = TextStyle(
      fontFamily: MjFont.sans,
      fontSize: fontSize,
      height: 1.85,
      color: color,
    );
    if (chapters.length < 2) {
      return _selectable(widget.text, style, key: const ValueKey('interpret-selectable-text'));
    }
    final visible = _chapterFilter == null
        ? [for (var i = 0; i < chapters.length; i++) i]
        : [_chapterFilter!];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in visible) ...[
          if (i != visible.first) const SizedBox(height: 12),
          KeyedSubtree(
            key: _chapterKeys.putIfAbsent(i, GlobalKey.new),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        chapters[i].title,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: fontSize,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                    TextButton(
                      key: ValueKey('interpret-copy-chapter-$i'),
                      onPressed: () => _copyChapter(chapters[i].body),
                      style: TextButton.styleFrom(
                        foregroundColor: MjColors.goldBright,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        shape: StadiumBorder(
                          side: BorderSide(
                            color: MjColors.goldLine.withValues(alpha: 0.32),
                          ),
                        ),
                      ),
                      child: const Text('复制本章'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _selectable(
                  chapters[i].body,
                  style,
                  key: i == 0
                      ? const ValueKey('interpret-selectable-text')
                      : null,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _selectable(String text, TextStyle style, {Key? key}) {
    if (_query.isEmpty) {
      return SelectableText(text, key: key, style: style);
    }
    return SelectableText.rich(
      TextSpan(style: style, children: _highlightSpans(text, _query, style)),
      key: key,
    );
  }
}

int _countMatches(String text, String query) {
  if (query.isEmpty) return 0;
  final lower = text.toLowerCase();
  final q = query.toLowerCase();
  var count = 0;
  var from = 0;
  while (true) {
    final i = lower.indexOf(q, from);
    if (i < 0) break;
    count++;
    from = i + q.length;
  }
  return count;
}

List<InlineSpan> _highlightSpans(String text, String query, TextStyle style) {
  if (query.isEmpty) return [TextSpan(text: text, style: style)];
  final lower = text.toLowerCase();
  final q = query.toLowerCase();
  final spans = <InlineSpan>[];
  var from = 0;
  while (true) {
    final i = lower.indexOf(q, from);
    if (i < 0) {
      spans.add(TextSpan(text: text.substring(from), style: style));
      break;
    }
    if (i > from) {
      spans.add(TextSpan(text: text.substring(from, i), style: style));
    }
    spans.add(
      TextSpan(
        text: text.substring(i, i + query.length),
        style: style.copyWith(
          backgroundColor: MjColors.goldBright.withValues(alpha: 0.28),
          color: MjColors.goldBright,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    from = i + query.length;
  }
  return spans;
}