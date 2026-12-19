import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

import '../update_controller.dart';
import 'ink_gold.dart';
import 'soft_restart.dart';
import 'update_progress.dart';
import 'update_texts.dart';

/// Show the update dialog for [controller.pendingPlan]. Returns true when the
/// update completed. Force updates hide "稍后" and cannot be dismissed.
Future<bool> showUpdateDialog(BuildContext context, UpdateController controller, {String locale = 'zh-CN'}) async {
  final plan = controller.pendingPlan;
  if (plan == null) return false;
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: !plan.force,
    barrierColor: const Color(0xB3000000),
    builder: (_) => UpdateDialog(controller: controller, plan: plan, locale: locale),
  );
  return r ?? false;
}

class UpdateDialog extends StatefulWidget {
  final UpdateController controller;
  final UpdatePlan plan;
  final String locale;

  const UpdateDialog({super.key, required this.controller, required this.plan, this.locale = 'zh-CN'});

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _started = false;

  Future<void> _start() async {
    var confirmed = false;
    if (await widget.controller.needsCellularConsent()) {
      if (!mounted) return;
      confirmed = await _confirmCellular(context, widget.plan.size);
      if (!confirmed) return;
    }
    setState(() => _started = true);
    unawaited(widget.controller.start(userConfirmedCellular: confirmed));
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return PopScope(
      canPop: !plan.force && !widget.controller.snapshot.isBusy,
      child: Dialog(
        backgroundColor: InkGold.card,
        surfaceTintColor: Colors.transparent,
        shape: InkGold.dialogShape(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final s = widget.controller.snapshot;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(plan.force ? 'IMPORTANT UPDATE' : 'RESOURCE UPDATE', style: InkGold.eyebrow),
                  const SizedBox(height: 8),
                  Text(plan.force ? '重要资源更新' : '发现新资源', style: InkGold.title),
                  const SizedBox(height: 6),
                  Text(
                    '版本 ${plan.targetVersion} · ${plan.kind == UpdateKind.patch ? '增量' : '完整'}包 ${formatBytes(plan.size)}',
                    style: InkGold.value,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    height: 1,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0x00C8A96A), Color(0x44C8A96A), Color(0x00C8A96A)]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: SingleChildScrollView(
                      child: Text(
                        plan.release.notesFor(widget.locale).isEmpty ? '优化资源内容。' : plan.release.notesFor(widget.locale),
                        style: InkGold.body.copyWith(color: InkGold.textSecondary),
                      ),
                    ),
                  ),
                  if (_started) ...[
                    const SizedBox(height: 18),
                    UpdateProgressView(snapshot: s),
                  ],
                  const SizedBox(height: 16),
                  _actions(context, s),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, UpdateSnapshot s) {
    final force = widget.plan.force;
    if (!_started) {
      return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (!force)
          TextButton(
            style: InkGold.textButton(),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('稍后'),
          ),
        const SizedBox(width: 8),
        ElevatedButton(style: InkGold.primaryButton(), onPressed: _start, child: const Text('立即更新')),
      ]);
    }
    if (s.isBusy) {
      return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (s.phase == UpdatePhase.downloading && !force)
          TextButton(style: InkGold.textButton(), onPressed: widget.controller.cancel, child: const Text('暂停')),
      ]);
    }
    if (s.phase == UpdatePhase.success) {
      return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (!s.restartSuggested)
          ElevatedButton(
            style: InkGold.primaryButton(),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('完成'),
          )
        else ...[
          TextButton(
            style: InkGold.textButton(),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('下次启动生效'),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: InkGold.primaryButton(),
            onPressed: () {
              Navigator.of(context).pop(true);
              SoftRestartScope.restart(context);
            },
            child: const Text('立即生效'),
          ),
        ],
      ]);
    }
    // failed
    final retryable = s.error?.retryable ?? false;
    return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      TextButton(
        style: InkGold.textButton(),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('关闭'),
      ),
      if (retryable || s.error?.kind == UpdateErrorKind.cancelled || s.error?.kind == UpdateErrorKind.cellularNotAllowed) ...[
        const SizedBox(width: 8),
        ElevatedButton(style: InkGold.primaryButton(), onPressed: _start, child: const Text('重试')),
      ],
    ]);
  }
}

Future<bool> _confirmCellular(BuildContext context, int bytes) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: InkGold.card,
      surfaceTintColor: Colors.transparent,
      shape: InkGold.dialogShape(),
      title: const Text('使用移动网络下载？', style: InkGold.title),
      content: Text('当前未连接 Wi-Fi，本次将消耗约 ${formatBytes(bytes)} 流量。', style: InkGold.body),
      actions: [
        TextButton(style: InkGold.textButton(), onPressed: () => Navigator.of(ctx).pop(false), child: const Text('等 Wi-Fi')),
        ElevatedButton(
          style: InkGold.primaryButton(),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('继续下载'),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Show "error" snack for terminal failures (used by manual checks).
void showUpdateSnack(BuildContext context, UpdateSnapshot s) {
  final text = s.phase == UpdatePhase.failed ? UpdateTexts.error(s.error) : UpdateTexts.phase(s.phase);
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
    backgroundColor: InkGold.card,
    content: Text(text, style: InkGold.body),
  ));
}
