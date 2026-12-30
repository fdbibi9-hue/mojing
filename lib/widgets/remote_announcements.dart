import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../state/remote_config.dart';
import 'surface.dart';

/// 服务端下发的公告 / 提醒横幅。
///
/// 没有公告（默认）时不占任何空间，界面与之前完全一致；
/// 服务端配置了对应位置的公告后自动出现，配置更新后自动刷新。
class MjRemoteAnnouncements extends StatelessWidget {
  const MjRemoteAnnouncements({super.key, required this.placement});

  final String placement;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RemoteConfigService.instance,
      builder: (context, _) {
        final items = RemoteConfigService.instance.config.announcementsFor(
          placement,
        );
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final a in items) ...[
              MjReminderBanner(
                title: a.title.isEmpty ? null : a.title,
                text: a.text,
                icon: Icons.campaign_outlined,
                tone: MjColors.goldLine,
              ),
              const SizedBox(height: MjGrid.s4),
            ],
          ],
        );
      },
    );
  }
}
