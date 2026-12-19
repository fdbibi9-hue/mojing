import 'package:flutter/material.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

import 'ink_gold.dart';
import 'update_texts.dart';

/// Pure display of an [UpdateSnapshot]: phase text, progress bar, bytes and speed.
class UpdateProgressView extends StatelessWidget {
  final UpdateSnapshot snapshot;
  const UpdateProgressView({super.key, required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final downloading = s.phase == UpdatePhase.downloading;
    final failed = s.phase == UpdatePhase.failed;
    final done = s.phase == UpdatePhase.success;
    final value = downloading ? s.progress : (done ? 1.0 : (failed ? 0.0 : null));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Icon(
            failed ? Icons.error_outline : (done ? Icons.check_circle_outline : Icons.auto_awesome),
            size: 18,
            color: failed ? InkGold.danger : InkGold.gold,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(UpdateTexts.phase(s.phase), style: InkGold.body)),
          if (downloading && s.progress != null)
            Text('${(s.progress! * 100).toStringAsFixed(0)}%', style: InkGold.value),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 4,
            backgroundColor: InkGold.line,
            valueColor: AlwaysStoppedAnimation<Color>(failed ? InkGold.danger : InkGold.gold),
          ),
        ),
        const SizedBox(height: 6),
        if (downloading && s.total > 0)
          Text(
            '${formatBytes(s.received)} / ${formatBytes(s.total)}'
            '${s.speed > 0 ? '  ·  ${formatBytes(s.speed)}/s' : ''}',
            style: InkGold.caption,
          ),
        if (failed) Text(UpdateTexts.error(s.error), style: InkGold.caption.copyWith(color: InkGold.danger)),
      ],
    );
  }
}
