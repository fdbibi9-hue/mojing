/// 墨荆东方留白光场与轻质感纸面容器（v2.5.0 简约轻量体系）。
///
/// 设计原则：
/// - 零实时 BackdropFilter，杜绝安卓切页与长列表滚动掉帧；
/// - 全部色彩统一取自 `MjColors`，严格零蓝色；
/// - 去除花哨色散棱边与多余光斑，保留温润墨韵/宣纸层次与 1px 发丝线。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/perf.dart';

double _c01(double v) => v.clamp(0.0, 1.0).toDouble();

// ===========================================================================
// 1. 运行时包装（保持接口兼容，零无谓重绘开销）
// ===========================================================================

class MjLiquidRuntime extends StatefulWidget {
  const MjLiquidRuntime({
    super.key,
    required this.child,
    required this.animationsEnabled,
    required this.glowEnabled,
    this.tickMs = 40,
  });

  final Widget child;
  final bool animationsEnabled;
  final bool glowEnabled;
  final int tickMs;

  @override
  State<MjLiquidRuntime> createState() => _MjLiquidRuntimeState();
}

class _MjLiquidRuntimeState extends State<MjLiquidRuntime> {
  @override
  Widget build(BuildContext context) => widget.child;
}

// ===========================================================================
// 2. 页面底层沉浸光场（单层静谧宣纸 / 墨韵温底，极低 GPU 占用）
// ===========================================================================

class _MjAmbientMarker extends InheritedWidget {
  const _MjAmbientMarker({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MjAmbientMarker>() != null;

  @override
  bool updateShouldNotify(covariant _MjAmbientMarker oldWidget) => false;
}

/// 页面底层沉浸光场。整棵树只允许铺一层：嵌套调用直接透出 child。
class MjImmersiveBackdrop extends StatelessWidget {
  const MjImmersiveBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (_MjAmbientMarker.of(context)) return child;
    final perf = MjPerfScope.of(context);
    return _MjAmbientMarker(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: MjImmersiveLightPainter(
                perf: perf,
                style: MjColors.style,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// 静谧墨韵 / 宣纸光场：三段温润底色 + 两抹极淡柔光，无高频重绘。
class MjImmersiveLightPainter extends CustomPainter {
  MjImmersiveLightPainter({required this.perf, this.style}) : super();

  final PerfFlags perf;
  final MjThemeStyle? style;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final rect = Offset.zero & size;

    if (kNoEffectsBuild) {
      canvas.drawRect(rect, Paint()..color = MjColors.inkBase);
      return;
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            MjColors.backdropTop,
            MjColors.backdropMid,
            MjColors.backdropBottom,
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    if (!perf.glowEnabled) return;

    final light = MjColors.isLight;
    final s = _c01(0.45 + 0.55 * perf.effectiveStrength);

    // 左上角一抹极淡暖金/古铜气韵
    _softWash(
      canvas,
      Offset(w * 0.16, h * 0.12),
      math.max(w * 0.78, 260),
      (light ? MjColors.goldLine : MjColors.goldBright).withValues(
        alpha: (light ? 0.10 : 0.065) * s,
      ),
    );

    // 右下角一抹极淡赭墨余韵
    _softWash(
      canvas,
      Offset(w * 0.86, h * 0.84),
      math.max(w * 0.72, 240),
      MjColors.liquidCopper.withValues(alpha: (light ? 0.06 : 0.045) * s),
    );
  }

  void _softWash(Canvas canvas, Offset center, double radius, Color color) {
    final r = Rect.fromCircle(center: center, radius: radius);
    canvas.drawRect(
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
          stops: const [0.0, 1.0],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(covariant MjImmersiveLightPainter old) =>
      old.perf.glowEnabled != perf.glowEnabled ||
      old.perf.effectiveStrength != perf.effectiveStrength ||
      old.style != style;
}

// ===========================================================================
// 3. 二级页面轻柔底膜（零模糊开销）
// ===========================================================================

class MjFrostedPageLayer extends StatelessWidget {
  const MjFrostedPageLayer({super.key});

  @override
  Widget build(BuildContext context) {
    if (kNoEffectsBuild) return const SizedBox.shrink();
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              MjColors.inkBase.withValues(alpha: 0.20),
              MjColors.inkBase.withValues(alpha: 0.06),
              MjColors.inkDeepest.withValues(alpha: 0.18),
            ],
            stops: const [0.0, 0.5, 1.0],
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// 4. 简约高雅纸面卡片（同心圆角 + 1px 发丝线 + 顶部细微高光 + 零 BackdropFilter）
// ===========================================================================

class MjGlassPanel extends StatefulWidget {
  const MjGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s5),
    this.radius = MjRadius.outer,
    this.onTap,
    this.tint,
    this.tinted = false,
    this.live = false,
    this.blur = false,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? tint;
  final bool tinted;
  final bool live;
  final bool blur;
  final String? semanticLabel;

  @override
  State<MjGlassPanel> createState() => _MjGlassPanelState();
}

class _MjGlassPanelState extends State<MjGlassPanel> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final perf = MjPerfScope.of(context);
    final light = MjColors.isLight;
    final r = widget.radius;
    final borderRadius = BorderRadius.circular(r);
    final tintColor = widget.tint ?? MjColors.goldLine;

    final Color bgColor;
    if (widget.tinted) {
      bgColor = Color.alphaBlend(
        tintColor.withValues(alpha: light ? 0.06 : 0.09),
        MjColors.inkCard,
      );
    } else {
      bgColor = MjColors.inkCard;
    }

    final borderColor = widget.tinted
        ? tintColor.withValues(alpha: light ? 0.34 : 0.38)
        : MjColors.hairline;

    final shadows = perf.shadowsEnabled && !kNoEffectsBuild
        ? [
            BoxShadow(
              color: MjColors.cardShadow,
              blurRadius: light ? 18 : 22,
              offset: Offset(0, light ? 6 : 10),
              spreadRadius: -6,
            ),
          ]
        : null;

    Widget surface = RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: borderRadius,
          border: Border.all(color: borderColor, width: 1),
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Stack(
            children: [
              // 顶部 1px 细腻宣纸/鎏金光泽线
              if (!kNoEffectsBuild)
                Positioned(
                  left: math.min(20.0, r),
                  right: math.min(20.0, r),
                  top: 0,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            MjColors.glassHighlight.withValues(alpha: 0),
                            MjColors.glassHighlight.withValues(
                              alpha: light ? 0.85 : 0.32,
                            ),
                            MjColors.glassHighlight.withValues(alpha: 0),
                          ],
                        ),
                      ),
                      child: const SizedBox(height: 1, width: double.infinity),
                    ),
                  ),
                ),
              Padding(padding: widget.padding, child: widget.child),
            ],
          ),
        ),
      ),
    );

    if (widget.onTap != null) {
      surface = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: borderRadius,
          splashColor: MjColors.goldBright.withValues(alpha: 0.08),
          highlightColor: MjColors.goldBright.withValues(alpha: 0.04),
          onHighlightChanged: (h) {
            if (_pressed != h) setState(() => _pressed = h);
          },
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap?.call();
          },
          child: surface,
        ),
      );

      if (perf.pressScaleEnabled && perf.animationsEnabled) {
        surface = AnimatedScale(
          scale: _pressed ? 0.985 : 1.0,
          duration: MjMotion.micro,
          curve: MjMotion.softOut,
          child: surface,
        );
      }
    }

    if (widget.semanticLabel != null) {
      surface = Semantics(
        label: widget.semanticLabel,
        button: widget.onTap != null,
        child: surface,
      );
    }
    return surface;
  }
}

// ===========================================================================
// 5. 底部悬浮抽屉容器（外圆角 24，清爽留白）
// ===========================================================================

class MjGlassSheet extends StatelessWidget {
  const MjGlassSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(
      MjGrid.s5,
      MjGrid.s3,
      MjGrid.s5,
      MjGrid.s6,
    ),
    this.radius = MjRadius.outer,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        MjGrid.s2,
        0,
        MjGrid.s2,
        MjGrid.s2 + bottomInset * 0.25,
      ),
      child: SizedBox(
        width: double.infinity,
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: MjColors.surfaceFloating,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: MjColors.hairlineStrong, width: 1),
              boxShadow: kNoEffectsBuild
                  ? null
                  : [
                      BoxShadow(
                        color: MjColors.cardShadow,
                        blurRadius: 28,
                        offset: const Offset(0, -4),
                        spreadRadius: -6,
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// 6. 轻量按压包装（克制 0.97 缩放 + 轻触觉）
// ===========================================================================

class MjPressable extends StatefulWidget {
  const MjPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = MjMotion.pressScale,
    this.haptic = true,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;
  final double? borderRadius;

  @override
  State<MjPressable> createState() => _MjPressableState();
}

class _MjPressableState extends State<MjPressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final perf = MjPerfScope.of(context);
    final enabled = widget.onTap != null;
    Widget child = widget.child;
    if (perf.pressScaleEnabled && perf.animationsEnabled) {
      child = AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: MjMotion.micro,
        curve: MjMotion.softOut,
        child: child,
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: enabled
            ? (_) {
                setState(() => _pressed = false);
                if (widget.haptic) HapticFeedback.lightImpact();
                widget.onTap?.call();
              }
            : null,
        child: child,
      ),
    );
  }
}
