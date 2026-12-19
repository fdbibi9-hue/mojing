import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';

/// AI 解读历史：本地保存的每一次解读记录（按账号分桶，最多 30 条）。
class AiHistoryPage extends StatefulWidget {
  const AiHistoryPage({super.key});

  @override
  State<AiHistoryPage> createState() => _AiHistoryPageState();
}

class _AiHistoryPageState extends State<AiHistoryPage> {
  List<AiHistoryEntry> _items = const [];
  bool _loading = true;
  bool _started = false;
  String _scope = 'guest';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _scope = AppScope.of(context).user?.id ?? 'guest';
    _load();
  }

  Future<void> _load() async {
    final items = await AiHistoryStore.load(scope: _scope);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    await AiHistoryStore.clear(scope: _scope);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return MjPageShell(
      title: 'AI 解读历史',
      subtitle: '本机保存 · 最多 ${AiHistoryStore.max} 条',
      actions: [
        if (_items.isNotEmpty)
          TextButton(
            onPressed: _clear,
            child: Text(
              '清空',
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
          if (_loading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s8),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: MjColors.goldLine,
                  ),
                ),
              ),
            )
          else if (_items.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s8),
              child: Text(
                '还没有 AI 解读记录。做一次解读（本地 / 快速 / 完整）后，这里会留下记录。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  height: 1.8,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else
            for (final e in _items) _tile(e),
        ],
      ),
    );
  }

  Widget _tile(AiHistoryEntry e) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: MjPaperCard(
        onTap: () => _show(e),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.title.isEmpty ? e.method : e.title,
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 15,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  _modeLabel(e.mode),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.tiny,
                    color: MjColors.goldBright,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              e.snippet,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  _fmt(e.at),
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 9,
                    color: MjColors.textMuted,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () async {
                    await AiHistoryStore.remove(e.id, scope: _scope);
                    await _load();
                  },
                  child: Text(
                    '删除',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.tiny,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _show(AiHistoryEntry e) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                MjGrid.s5, MjGrid.s3, MjGrid.s5, MjGrid.s4),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${e.title.isEmpty ? e.method : e.title} · ${_modeLabel(e.mode)}',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 17,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: Icon(Icons.close,
                        size: 18, color: MjColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _fmt(e.at),
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 9,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    e.text,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 13.5,
                      height: 1.8,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  static String _modeLabel(String mode) => switch (mode) {
        'local' => '本地',
        'full' => '完整',
        _ => '快速',
      };

  static String _fmt(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }
}
