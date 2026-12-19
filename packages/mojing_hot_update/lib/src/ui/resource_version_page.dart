import 'package:flutter/material.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

import '../update_controller.dart';
import 'check_update_button.dart';
import 'ink_gold.dart';
import 'update_progress.dart';
import 'update_settings_page.dart';
import 'update_texts.dart';

/// Resource version information: effective version, built-in version, backups,
/// history, manual actions (check / rollback / reset / export logs).
class ResourceVersionPage extends StatefulWidget {
  final UpdateController controller;

  /// Called with the exported log file (e.g. share via share_plus).
  final void Function(String path)? onLogsExported;

  /// Called after an update / rollback / reset changes the active resource
  /// version, so the host app can reload its in-memory hot content.
  final VoidCallback? onResourcesChanged;

  const ResourceVersionPage({
    super.key,
    required this.controller,
    this.onLogsExported,
    this.onResourcesChanged,
  });

  @override
  State<ResourceVersionPage> createState() => _ResourceVersionPageState();
}

class _ResourceVersionPageState extends State<ResourceVersionPage> {
  ActiveState? _info;
  int _infoRequest = 0;
  String? _seenActive;

  String? _currentActive() {
    final c = widget.controller;
    return c.snapshot.activeVersion ?? c.manager.store.activeVersion;
  }

  @override
  void initState() {
    super.initState();
    _seenActive = _currentActive();
    widget.controller.addListener(_onControllerChanged);
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final req = ++_infoRequest;
    final info = await widget.controller.info();
    if (!mounted || req != _infoRequest) return;
    setState(() {
      _info = info;
    });
  }

  @override
  void didUpdateWidget(covariant ResourceVersionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _seenActive = _currentActive();
      widget.controller.addListener(_onControllerChanged);
      _loadInfo();
    }
  }

  /// Re-query the effective resource state whenever the active version
  /// reported by the controller actually changes (update / rollback / reset).
  /// Keeping the state in a plain field avoids a stale completed Future
  /// lingering inside FutureBuilder after the update finishes.
  void _onControllerChanged() {
    final now = _currentActive();
    if (now == _seenActive) return;
    _seenActive = now;
    widget.onResourcesChanged?.call();
    // Reflect the new active version immediately so the previous version /
    // backups are never left on screen while the detailed state is reloaded.
    if (mounted) {
      setState(() {
        if (now == null) {
          _info = ActiveState(null, 0, 0, const [], false);
        } else {
          final old = _info;
          _info = ActiveState(
            now,
            old?.fileCount ?? 0,
            old?.totalSize ?? 0,
            (old?.backups ?? const <BackupEntry>[])
                .where((b) => b.version != now)
                .toList(),
            old?.switchPending ?? false,
          );
        }
      });
    }
    _loadInfo();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        barrierColor: const Color(0xB3000000),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          child: InkGlassPanel(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: InkGold.title),
                const SizedBox(height: 12),
                Text(body, style: InkGold.body.copyWith(color: InkGold.textSecondary)),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(style: InkGold.textButton(), onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                    const SizedBox(width: 6),
                    ElevatedButton(style: InkGold.primaryButton(), onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ) ??
      false;

  static String _time(int ms, {bool short = false}) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    final hm = '${two(t.hour)}:${two(t.minute)}';
    return short ? '${two(t.month)}-${two(t.day)} $hm' : '${t.year}-${two(t.month)}-${two(t.day)} $hm';
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return InkGlassScaffold(
      appBar: InkGold.appBar('资源版本', actions: [
        IconButton(
          icon: const Icon(Icons.tune_rounded, color: InkGold.gold),
          tooltip: '更新设置',
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => UpdateSettingsPage(controller: c))),
        ),
      ]),
      body: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
              final info = _info;
              final hot = info?.version != null;
              final backups = info?.backups ?? const <BackupEntry>[];
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  _hero(c, info, hot),
                  if (c.snapshot.isBusy || c.snapshot.phase == UpdatePhase.failed) ...[
                    const SizedBox(height: 14),
                    _panel([UpdateProgressView(snapshot: c.snapshot)]),
                  ],
                  const SizedBox(height: 18),
                  Center(child: CheckUpdateButton(controller: c)),
                  const SizedBox(height: 26),
                  _section('BACKUPS', '备份', '最多保留 ${c.manager.config.maxBackups} 份'),
                  _panel([
                    if (backups.isEmpty) const Text('暂无备份', style: InkGold.caption),
                    for (var i = 0; i < backups.length; i++) ...[
                      if (i > 0) const _Hair(),
                      _row(backups[i].version, _time(backups[i].createdAt)),
                    ],
                  ]),
                  const SizedBox(height: 22),
                  _section('HISTORY', '更新记录', '最近 15 条'),
                  _panel([
                    if (c.history.isEmpty) const Text('暂无记录', style: InkGold.caption),
                    for (final (i, h) in c.history.take(15).indexed) ...[
                      if (i > 0) const _Hair(),
                      _historyRow(h),
                    ],
                  ]),
                  const SizedBox(height: 26),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        style: InkGold.outlineButton(),
                        icon: const Icon(Icons.history_rounded, size: 16),
                        onPressed: c.snapshot.isBusy || backups.isEmpty
                            ? null
                            : () async {
                                if (await _confirm('回滚资源', '恢复到上一个可用的资源版本？')) {
                                  await c.rollback();
                                }
                              },
                        label: const Text('回滚上一版'),
                      ),
                      OutlinedButton.icon(
                        style: InkGold.outlineButton(),
                        icon: const Icon(Icons.restore_rounded, size: 16),
                        onPressed: c.snapshot.isBusy || !hot
                            ? null
                            : () async {
                                if (await _confirm('恢复内置资源', '将删除全部热更新资源，使用 App 自带资源。')) {
                                  await c.resetToBuiltin();
                                }
                              },
                        label: const Text('恢复内置资源'),
                      ),
                      OutlinedButton.icon(
                        style: InkGold.outlineButton(),
                        icon: const Icon(Icons.ios_share_rounded, size: 16),
                        onPressed: () async {
                          String message;
                          try {
                            final f = await c.exportLogs();
                            widget.onLogsExported?.call(f.path);
                            message = '日志已导出：${f.path}';
                          } catch (e) {
                            message = '导出失败：$e';
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: InkGold.card,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: InkGold.line),
                              ),
                              content: Text(message, style: InkGold.caption.copyWith(color: InkGold.text)),
                            ));
                          }
                        },
                        label: const Text('导出更新日志'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    '资源更新只包含词条、模板、图片、音频等静态内容，不会更改 App 程序本身。',
                    textAlign: TextAlign.center,
                    style: InkGold.caption,
                  ),
                ],
              );
          },
        ),
    );
  }

  Widget _hero(UpdateController c, ActiveState? info, bool hot) {
    return InkGlassPanel(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('ACTIVE RESOURCES', style: InkGold.eyebrow),
            const Spacer(),
            _chip(hot ? '热更新' : '内置', hot ? InkGold.gold : InkGold.muted),
          ]),
          const SizedBox(height: 10),
          Text(
            info?.version ?? c.builtInVersion,
            style: InkGold.title.copyWith(fontSize: 26, color: InkGold.gold, letterSpacing: 0.5),
          ),
          const SizedBox(height: 4),
          Text(UpdateTexts.phase(c.snapshot.phase), style: InkGold.caption),
          const SizedBox(height: 14),
          const _Hair(),
          const SizedBox(height: 10),
          _row('内置版本', c.builtInVersion),
          _row('资源来源', hot ? '热更新目录' : 'App 内置资源'),
          if (info != null && hot) _row('文件', '${info.fileCount} 个 · ${formatBytes(info.totalSize)}'),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.5)),
          color: color.withValues(alpha: 0.10),
        ),
        child: Text(text, style: InkGold.caption.copyWith(color: color, fontSize: 11)),
      );

  Widget _historyRow(HistoryEntry h) {
    final color = switch (h.result) {
      'success' => InkGold.ok,
      'failed' => InkGold.danger,
      _ => InkGold.gold,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(UpdateTexts.history(h.result), style: InkGold.body.copyWith(fontSize: 13.5, height: 1.4)),
            Text('${h.from ?? '内置'} → ${h.to ?? '内置'}', style: InkGold.caption.copyWith(fontSize: 11.5)),
          ]),
        ),
        Text(_time(h.time, short: true), style: InkGold.value.copyWith(fontSize: 11.5)),
      ]),
    );
  }

  Widget _section(String eyebrow, String title, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 4, right: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(title, style: InkGold.title.copyWith(fontSize: 16)),
            const SizedBox(width: 8),
            Text(hint, style: InkGold.caption.copyWith(fontSize: 11)),
            const Spacer(),
            Text(eyebrow, style: InkGold.eyebrow),
          ],
        ),
      );

  Widget _panel(List<Widget> children) => InkGlassPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(k, style: InkGold.body.copyWith(fontSize: 13.5, color: InkGold.textSecondary))),
          Flexible(child: Text(v, textAlign: TextAlign.right, style: InkGold.value)),
        ]),
      );
}

class _Hair extends StatelessWidget {
  const _Hair();
  @override
  Widget build(BuildContext context) => Container(
        height: 1,
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0x00C8A96A), Color(0x33C8A96A), Color(0x00C8A96A)]),
        ),
      );
}
