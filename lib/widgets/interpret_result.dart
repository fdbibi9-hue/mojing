import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../remote/ai_api.dart';

/// 解读三档的独立缓存：本地 / 快速 / 完整各自保留结果、错误与请求号，
/// 切换档位不会覆盖或重复扣费，也不会再弹出额外的顶层小窗。
class InterpretCache {
  final Map<InterpretMode, String> _texts = {};
  final Map<InterpretMode, String> _errors = {};
  final Map<InterpretMode, String> _reqIds = {};
  final Set<InterpretMode> _busy = {};

  String? textFor(InterpretMode m) => _texts[m];
  String? errorFor(InterpretMode m) => _errors[m];
  bool isBusy(InterpretMode m) => _busy.contains(m);

  void clear() {
    _texts.clear();
    _errors.clear();
    _reqIds.clear();
    _busy.clear();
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
    if (success) _reqIds.remove(m);
  }
}

/// 统一的 AI 解读结果卡片：正文可选（长按选择片段复制），右上角一键复制全文。
class InterpretResultCard extends StatelessWidget {
  const InterpretResultCard({
    super.key,
    required this.title,
    required this.text,
  });

  final String title;
  final String text;

  Future<void> _copyAll(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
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

  @override
  Widget build(BuildContext context) {
    return Container(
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
                        title,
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
                  onPressed: () => _copyAll(context),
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
          Divider(
            height: 1,
            thickness: 1,
            color: MjColors.goldLine.withValues(alpha: 0.14),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: SelectableText(
              text,
              key: const ValueKey('interpret-selectable-text'),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13.5,
                height: 1.85,
                color: MjColors.textPrimary,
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
                Text(
                  '长按正文可选择任意片段复制',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}