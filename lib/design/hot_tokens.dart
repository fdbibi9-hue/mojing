/// 资源热更的样式令牌（`tokens.json`）。
///
/// 与 `tokens.dart` 的编译期常量同源，放进资源包是为了不重新发版也能调色板、
/// 圆角与栅格参数。运行时读取后，组件可用 [MjHotTokens.color] / [radius] 取值，
/// 取不到时回退到编译期常量。
library;

import 'dart:convert';
import 'dart:ui' show Color;

import '../update/app_updater.dart' show readHotText;

abstract final class MjHotTokens {
  static Map<String, dynamic> _data = const {};

  static bool get loaded => _data.isNotEmpty;

  /// 原始令牌表（colors / grid / radius / fontSizes / gridSpec…）
  static Map<String, dynamic> get raw => _data;

  /// 读取资源包 `tokens.json`；坏包不生效，组件继续用 `tokens.dart` 常量。
  static Future<void> load() async {
    _data = const {};
    try {
      final text = await readHotText('tokens.json');
      if (text == null || text.isEmpty) return;
      final j = jsonDecode(text);
      if (j is Map) _data = Map<String, dynamic>.from(j);
    } catch (_) {
      // 坏资源包不生效
    }
  }

  /// 取热更颜色（`#AARRGGBB` 或 `#RRGGBB`），没有则返回 null。
  static Color? color(String name) {
    final colors = _data['colors'];
    if (colors is! Map) return null;
    final v = colors[name];
    if (v is! String) return null;
    var hex = v.replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    final n = int.tryParse(hex, radix: 16);
    return n == null ? null : Color(n);
  }

  /// 取热更数值（如 radius.outer / grid.s4）。
  static double? number(String group, String key) {
    final g = _data[group];
    if (g is! Map) return null;
    final v = g[key];
    return v is num ? v.toDouble() : null;
  }
}
