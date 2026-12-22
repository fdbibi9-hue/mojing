/// 墨荆基础组件：沉浸光场 / 液态玻璃卡片 / 液态胶囊按钮。
///
/// 视觉底层委派给 `liquid_glass.dart`，本文件只保留全应用统一的组件 API。
/// - 卡片：超椭圆圆角、实时背景模糊、暖墨玻璃、水滴镜面高光、色散棱边与焦散
/// - 按钮：液态金玻璃主按钮 / 透明玻璃次按钮，按压回弹 + 震动 + 手指光斑
/// - 光场：深墨底 + 五层游动柔光 + 手指触发的暖金光晕
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../state/perf.dart';
import 'liquid_glass.dart';

/// 页面底层沉浸光场（全应用统一入口）。
///
/// [glass] 为 true 时在光场之上再铺一层全页毛玻璃底膜（二级页面统一使用）。
class MjAmbientBackdrop extends StatelessWidget {
  const MjAmbientBackdrop({
    super.key,
    required this.child,
    this.glass = false,
  });

  final Widget child;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    if (!glass) return MjImmersiveBackdrop(child: child);
    return MjImmersiveBackdrop(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: MjFrostedPageLayer()),
          child,
        ],
      ),
    );
  }
}

/// 玻璃卡片（清透款）：80% 页面内容使用，克制无色、只留光影。
class MjPaperCard extends StatelessWidget {
  const MjPaperCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s6),
    this.onTap,
    this.radius = MjRadius.outer,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) => MjGlassPanel(
        padding: padding,
        radius: radius,
        onTap: onTap,
        child: child,
      );
}

/// 液态玻璃核心数据卡（20% 重点卡）：内部叠一层淡彩光晕。
class MjGlassCard extends StatelessWidget {
  MjGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s6),
    this.onTap,
    this.radius = MjRadius.outer,
    this.tint,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? tint;

  @override
  Widget build(BuildContext context) => MjGlassPanel(
        padding: padding,
        radius: radius,
        onTap: onTap,
        tint: tint ?? MjColors.glowGold,
        tinted: true,
        child: child,
      );
}

/// 液态胶囊按钮：主按钮为金色液态玻璃，次按钮为清透玻璃。
class MjPillButton extends StatelessWidget {
  const MjPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = true,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;

  /// true = 金色液态玻璃主按钮；false = 清透玻璃次按钮
  final bool filled;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) => _MjLiquidButton(
        label: label,
        onPressed: onPressed,
        filled: filled,
        icon: icon,
        expand: expand,
      );
}

class _MjLiquidButton extends StatefulWidget {
  const _MjLiquidButton({
    required this.label,
    required this.onPressed,
    required this.filled,
    required this.icon,
    required this.expand,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final IconData? icon;
  final bool expand;

  @override
  State<_MjLiquidButton> createState() => _MjLiquidButtonState();
}

class _MjLiquidButtonState extends State<_MjLiquidButton> {
  bool _pressed = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  late final Listenable _repaint =
      Listenable.merge([MjLiquidClock.frame, _pointer]);

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  void _point(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0) return;
    final l = box.globalToLocal(global);
    _pointer.value = Offset(
      (l.dx / box.size.width).clamp(0.0, 1.0),
      (l.dy / box.size.height).clamp(0.0, 1.0),
    );
  }

  void _down(PointerDownEvent e) {
    if (widget.onPressed == null) return;
    _point(e.position);
    setState(() => _pressed = true);
  }

  void _move(PointerMoveEvent e) {
    if (!_pressed) return;
    _point(e.position);
  }

  void _up(PointerEvent e) {
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final perf = MjPerfScope.of(context);
    final enabled = widget.onPressed != null;
    final primary = widget.filled;
    final light = MjColors.isLight;
    final fx = perf.glassFxEnabled ? perf.effectiveStrength : 0.0;
    final faceAlpha = perf.glassFaceAlpha;

    final Color fg;
    if (!enabled) {
      fg = primary
          ? MjColors.textOnGold.withValues(alpha: 0.42)
          : MjColors.textMuted.withValues(alpha: 0.65);
    } else {
      fg = primary ? MjColors.textOnGold : MjColors.goldBright;
    }

    final LinearGradient gradient;
    if (primary) {
      gradient = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: light
            ? (enabled
                ? const [
                    Color(0xFF30363D),
                    Color(0xFF1B1F24),
                    Color(0xFF101316),
                  ]
                : const [
                    Color(0x999DA3A9),
                    Color(0x99838990),
                  ])
            : (enabled
                ? const [
                    Color(0xEFFFF3D8),
                    Color(0xEBF0D296),
                    Color(0xD9C79750),
                  ]
                : const [
                    Color(0x6688775A),
                    Color(0x66705E44),
                  ]),
        stops: enabled ? const [0.0, 0.48, 1.0] : null,
      );
    } else {
      gradient = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: light
            ? [
                const Color(0xFFFDFEFE).withValues(alpha: enabled ? 0.98 : 0.58),
                const Color(0xFFF7F9F9).withValues(alpha: enabled ? 0.94 : 0.55),
                const Color(0xFFEDF0F1).withValues(alpha: enabled ? 0.90 : 0.52),
              ]
            : [
                Colors.white.withValues(alpha: enabled ? 0.12 : 0.04),
                const Color(0xFF17110C).withValues(
                  alpha: (faceAlpha - 0.10).clamp(0.20, 0.70),
                ),
                const Color(0xFF0A0705).withValues(
                  alpha: (faceAlpha + 0.08).clamp(0.25, 0.82),
                ),
              ],
        stops: const [0.0, 0.42, 1.0],
      );
    }

    final textWidget = Text(
      widget.label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: MjFont.body,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
        color: fg,
      ),
    );

    final row = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 18, color: fg),
          const SizedBox(width: MjGrid.s2),
        ],
        if (widget.expand)
          Expanded(child: textWidget)
        else
          Flexible(child: textWidget),
      ],
    );

    final face = Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              gradient: gradient,
            ),
          ),
        ),
        if (primary && enabled)
          Positioned.fill(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: light ? 0.16 : 0.20),
                    Colors.transparent,
                    light
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0x33FFF3D8),
                  ],
                  stops: const [0.0, 0.42, 1.0],
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: MjGlassSpecularPainter(
                radius: 25,
                strength: primary ? math.max(fx, 0.68) : fx,
                dispersion: perf.glass.dispersion,
                tint: primary
                    ? (light ? const Color(0xFF1B1F24) : const Color(0xFFE4C47F))
                    : MjColors.goldLine,
                live: perf.animationsEnabled,
                pointer: _pointer,
                press: _pressed ? 1.0 : 0.0,
                repaint: _repaint,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 30,
              maxWidth: widget.expand
                  ? double.infinity
                  : (MediaQuery.sizeOf(context).width - 96).clamp(100.0, 520.0),
            ),
            child: row,
          ),
        ),
      ],
    );

    Widget clipped = ClipPath(
      clipper: ShapeBorderClipper(
        shape: const StadiumBorder(),
        textDirection: TextDirection.ltr,
      ),
      child: perf.blurEnabled
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: perf.blurSigma * 0.85,
                sigmaY: perf.blurSigma * 0.85,
              ),
              child: face,
            )
          : face,
    );

    final shadows = perf.shadowsEnabled
        ? (light
            ? [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: primary ? (enabled ? 0.16 : 0.06) : 0.10,
                  ),
                  blurRadius: primary ? 18 : 14,
                  offset: const Offset(0, 6),
                  spreadRadius: primary ? -4 : -3,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : [
                BoxShadow(
                  color: primary
                      ? const Color(0xFFE4C47F)
                          .withValues(alpha: enabled ? 0.24 : 0.08)
                      : Colors.black.withValues(alpha: 0.34),
                  blurRadius: primary ? 24 : 18,
                  offset: const Offset(0, 9),
                  spreadRadius: primary ? -4 : -3,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.26),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ])
        : null;

    Widget button = DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: shadows,
      ),
      child: clipped,
    );

    if (perf.pressScaleEnabled && perf.animationsEnabled) {
      button = AnimatedScale(
        scale: _pressed ? perf.pressScale : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutBack,
        child: button,
      );
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: Listener(
        behavior: HitTestBehavior.deferToChild,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  widget.onPressed?.call();
                }
              : null,
          child: widget.expand
              ? SizedBox(width: double.infinity, child: button)
              : button,
        ),
      ),
    );
  }
}

/// 发丝分隔线：暖金渐隐，像纸面上一根被光扫过的细线。
class MjHairLine extends StatelessWidget {
  const MjHairLine({super.key, this.vertical = false, this.opacity = 0.2});

  final bool vertical;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final a = opacity.clamp(0.0, 1.0);
    if (vertical) {
      return Container(
        width: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              MjColors.goldLine.withValues(alpha: a * 0.2),
              MjColors.goldLine.withValues(alpha: a),
              MjColors.goldLine.withValues(alpha: a * 0.2),
            ],
          ),
        ),
      );
    }
    return Container(
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            MjColors.goldLine.withValues(alpha: a * 0.7),
            MjColors.goldLine.withValues(alpha: a * 0.25),
            MjColors.goldLine.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
      ),
    );
  }
}

/// 区块标题：编号（小玻璃胶囊） + 衬线标题 + 延伸发丝线。
class MjSectionTitle extends StatelessWidget {
  const MjSectionTitle({
    super.key,
    required this.index,
    required this.title,
    this.trailing,
  });

  final String index;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.hasBoundedWidth;
        return Row(
          mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.pill),
                color: MjColors.isLight
                    ? MjColors.goldLine.withValues(alpha: 0.10)
                    : const Color(0x14FFF1D9),
                border: Border.all(
                  color: MjColors.isLight
                      ? MjColors.goldLine.withValues(alpha: 0.35)
                      : const Color(0x40F5E7C8),
                  width: 0.8,
                ),
              ),
              child: Text(
                index,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.tiny,
                  color: MjColors.goldBright,
                  letterSpacing: 1.2,
                  fontFeatures: MjFont.tabularNums,
                ),
              ),
            ),
            const SizedBox(width: MjGrid.s3),
            Text(
              title,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: MjFont.h,
                color: MjColors.textPrimary,
                height: MjFont.lineTitle,
              ),
            ),
            if (bounded) ...[
              const SizedBox(width: MjGrid.s4),
              const Expanded(child: MjHairLine()),
            ],
            if (trailing != null) ...[
              if (!bounded) const SizedBox(width: MjGrid.s3),
              if (bounded) const SizedBox(width: MjGrid.s3),
              trailing!,
            ],
          ],
        );
      },
    );
  }
}