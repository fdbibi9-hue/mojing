import 'package:flutter/widgets.dart';

import '../res_loader.dart';

/// Rebuilds the whole widget tree below it with a fresh key, so new hot
/// resources are visible without killing the process ("立即生效").
///
/// ```dart
/// runApp(const SoftRestartScope(child: MojingApp()));
/// ```
class SoftRestartScope extends StatefulWidget {
  final Widget child;
  const SoftRestartScope({super.key, required this.child});

  static void restart(BuildContext context) {
    context.findAncestorStateOfType<_SoftRestartScopeState>()?._restart();
  }

  @override
  State<SoftRestartScope> createState() => _SoftRestartScopeState();
}

class _SoftRestartScopeState extends State<SoftRestartScope> {
  Key _key = UniqueKey();

  void _restart() {
    ResLoader.instance.clearCache();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    setState(() => _key = UniqueKey());
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _key, child: widget.child);
}
