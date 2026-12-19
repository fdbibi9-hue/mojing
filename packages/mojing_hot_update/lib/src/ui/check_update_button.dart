import 'package:flutter/material.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

import '../update_controller.dart';
import 'ink_gold.dart';
import 'update_dialog.dart';

/// "检查资源更新" button: manual check, then dialog or snack.
class CheckUpdateButton extends StatelessWidget {
  final UpdateController controller;
  const CheckUpdateButton({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final busy = controller.snapshot.isBusy;
        return ElevatedButton.icon(
          style: InkGold.primaryButton(),
          onPressed: busy ? null : () => _check(context),
          icon: busy
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: InkGold.ink))
              : const Icon(Icons.sync, size: 18),
          label: Text(busy ? '处理中…' : '检查资源更新'),
        );
      },
    );
  }

  Future<void> _check(BuildContext context) async {
    final d = await controller.check(manual: true);
    if (!context.mounted) return;
    if (d?.type == DecisionType.update) {
      await showUpdateDialog(context, controller);
    } else {
      showUpdateSnack(context, controller.snapshot);
    }
  }
}
