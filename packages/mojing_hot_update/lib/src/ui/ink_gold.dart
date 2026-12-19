import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Mojing "ink & gold" palette, aligned with the app design tokens
/// (`MjColors` / `MjFont` in app-flutter/lib/design/tokens.dart).
/// Deep ink, warm gold, paper text. Never blue.
abstract final class InkGold {
  static const Color ink = Color(0xFF0B0704);
  static const Color inkBase = Color(0xFF100B07);
  static const Color card = Color(0xFF1C150E);
  static const Color line = Color(0x33C8A96A);
  static const Color gold = Color(0xFFE4C47F);
  static const Color goldLine = Color(0xFFC8A96A);
  static const Color goldSoft = Color(0x66C8A96A);
  static const Color text = Color(0xFFF5E7C8);
  static const Color textSecondary = Color(0xFFC7B89A);
  static const Color muted = Color(0xFF9A8B70);
  static const Color onGold = Color(0xFF14120B);
  static const Color danger = Color(0xFFC05A4A);
  static const Color ok = Color(0xFF7FB79A);

  static const String serif = 'ZWWenKai';
  static const String sans = 'ZWSansSC';
  static const String mono = 'ZWMono';

  static const TextStyle title = TextStyle(
    fontFamily: serif,
    color: text,
    fontSize: 19,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.2,
    height: 1.3,
  );
  static const TextStyle body = TextStyle(fontFamily: sans, color: text, fontSize: 14, height: 1.65);
  static const TextStyle caption = TextStyle(fontFamily: sans, color: muted, fontSize: 12, height: 1.5);
  static const TextStyle eyebrow = TextStyle(
    fontFamily: mono,
    color: goldLine,
    fontSize: 9,
    letterSpacing: 1.6,
  );
  static const TextStyle value = TextStyle(
    fontFamily: sans,
    color: textSecondary,
    fontSize: 12.5,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static ButtonStyle primaryButton() => ElevatedButton.styleFrom(
        backgroundColor: gold,
        foregroundColor: onGold,
        disabledBackgroundColor: goldSoft,
        disabledForegroundColor: onGold,
        elevation: 0,
        textStyle: const TextStyle(fontFamily: sans, fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0.6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      );

  static ButtonStyle textButton() => TextButton.styleFrom(
        foregroundColor: textSecondary,
        textStyle: const TextStyle(fontFamily: sans, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      );

  static ButtonStyle outlineButton() => OutlinedButton.styleFrom(
        foregroundColor: gold,
        disabledForegroundColor: muted.withValues(alpha: 0.5),
        side: const BorderSide(color: goldSoft),
        textStyle: const TextStyle(fontFamily: sans, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      );

  /// Glass-like card: warm translucent ink gradient, hairline gold border, soft depth.
  static BoxDecoration panel() => BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x8C231A11), Color(0x73140E09)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 24, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x14C8A96A), blurRadius: 30, spreadRadius: -6),
        ],
      );

  static ShapeBorder dialogShape() => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: line),
      );

  /// Page background: deep ink with a faint warm glow from the top.
  static const BoxDecoration pageBackground = BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, -1.1),
      radius: 1.3,
      colors: [Color(0xFF241A10), ink],
    ),
  );

  static AppBar appBar(String title, {List<Widget>? actions}) => AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: text,
        centerTitle: true,
        title: Text(title, style: InkGold.title.copyWith(fontSize: 18, letterSpacing: 3)),
        actions: actions,
      );
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// 热更资源二级页统一毛玻璃外壳：环境光场 + 全页模糊玻璃膜。
class InkGlassScaffold extends StatelessWidget {
  const InkGlassScaffold({super.key, this.appBar, required this.body});

  final PreferredSizeWidget? appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(decoration: InkGold.pageBackground),
        Positioned(
          left: -90,
          top: -60,
          width: 320,
          height: 320,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                const Color(0xFFD9B877).withValues(alpha: 0.18),
                Colors.transparent,
              ]),
            ),
          ),
        ),
        Positioned(
          right: -110,
          bottom: -80,
          width: 360,
          height: 360,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                const Color(0xFFA86243).withValues(alpha: 0.13),
                Colors.transparent,
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(7, 3, 7, 7),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0x26FFF1D9), Color(0x12C8A96A), Color(0x20070504)],
                    stops: [0.0, 0.28, 1.0],
                  ),
                  border: Border.all(
                    color: const Color(0xFFFFF3DD).withValues(alpha: 0.20),
                  ),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  appBar: appBar,
                  body: body,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 带实时背景模糊的墨金玻璃卡片，资源版本页所有面板统一使用。
class InkGlassPanel extends StatelessWidget {
  const InkGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: DecoratedBox(
          decoration: InkGold.panel(),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
