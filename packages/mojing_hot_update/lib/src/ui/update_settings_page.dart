import 'package:flutter/material.dart';

import '../update_controller.dart';
import 'ink_gold.dart';

/// Update preferences: cellular downloads, silent auto update, restart prompt.
class UpdateSettingsPage extends StatelessWidget {
  final UpdateController controller;
  const UpdateSettingsPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return InkGlassScaffold(
      appBar: InkGold.appBar('资源更新设置'),
      body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final s = controller.settings;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 10),
                  child: Text('PREFERENCES', style: InkGold.eyebrow),
                ),
                InkGlassPanel(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
                  child: Column(children: [
                    _tile(
                      icon: Icons.auto_awesome_rounded,
                      title: '自动静默更新',
                      subtitle: '在 Wi-Fi 下自动下载并应用资源更新',
                      value: s.silentAuto,
                      onChanged: (v) => controller.saveSettings(s.copyWith(silentAuto: v)),
                    ),
                    const _Divider(),
                    _tile(
                      icon: Icons.signal_cellular_alt_rounded,
                      title: '允许使用移动网络',
                      subtitle: '关闭时，较大的资源包在移动网络下会先询问',
                      value: s.allowCellular,
                      onChanged: (v) => controller.saveSettings(s.copyWith(allowCellular: v)),
                    ),
                    const _Divider(),
                    _tile(
                      icon: Icons.bolt_rounded,
                      title: '更新后提示立即生效',
                      subtitle: '关闭时，新资源在下次启动时生效',
                      value: s.promptRestart,
                      onChanged: (v) => controller.saveSettings(s.copyWith(promptRestart: v)),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '资源更新只包含图片、词条、模板、音频等静态内容，不会更新 App 程序本身；'
                    '每个资源包都会校验完整性，失败自动回滚。',
                    style: InkGold.caption,
                  ),
                ),
              ],
            );
          },
        ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: Icon(icon, color: InkGold.gold, size: 20),
        title: Text(title, style: InkGold.body.copyWith(fontSize: 14.5)),
        subtitle: Text(subtitle, style: InkGold.caption),
        value: value,
        onChanged: onChanged,
        activeThumbColor: InkGold.onGold,
        activeTrackColor: InkGold.gold,
        inactiveThumbColor: InkGold.muted,
        inactiveTrackColor: const Color(0x221C150E),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? InkGold.gold : InkGold.goldSoft,
        ),
      );
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) => const Divider(height: 1, indent: 52, endIndent: 16, color: InkGold.line);
}
