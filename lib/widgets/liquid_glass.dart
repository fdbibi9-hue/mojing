/// 墨荆液态玻璃光学系统（Apple Liquid Glass × 华为沉浸光感）
///
/// 这不是简单的“半透明 + 模糊”，而是把界面拆成三层真实光路：
///   1. 沉浸光场：深墨底上 5 层低饱和彩色柔光缓慢游动，手指触碰时在玻璃背后
///      亮起柔和的暖金光晕（全局只跑低帧率 Ticker，不重建组件树）。
///   2. 液态玻璃：每块玻璃独立采样背景 → 实时高斯模糊 → 暖墨染色 → 超椭圆圆角 →
///      顶边/左边 1.5px 镜面高光 → 色散棱边 → 底部内阴影 → 移动焦散光带 →
///      手指按压处随位置游走的折射亮斑。
///   3. 交互：按压轻微张力回弹、点击震动、底栏可按住拖动并跟手切换、面板从底部
///      液态浮起，所有高光与光场共用同一条相位时钟，全应用光向一致。
///
/// 低画质三档自动关闭模糊/动画，仅保留静态深墨柔光与细高光，保证可读与省电。
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/perf.dart';

double _c01(double v) => v.isFinite ? (v < 0 ? 0.0 : (v > 1 ? 1.0 : v)) : 0.0;

/// 全局液态光场时钟。所有玻璃组件共享同一相位，光向不会各走各的。
class MjLiquidClock {
  MjLiquidClock._();

  /// 0–1 循环相位（约 34 秒一轮慢光）
  static final ValueNotifier<double> phase = ValueNotifier<double>(0.17);

  /// 手指光晕能量 0–1
  static final ValueNotifier<double> energy = ValueNotifier<double>(0.0);

  /// 归一化屏幕坐标（0–1）
  static final ValueNotifier<Offset?> touch = ValueNotifier<Offset?>(null);

  /// 所有光学画笔共用的重绘信号
  static final Listenable frame = Listenable.merge([phase, energy, touch]);

  static void reset() {
    phase.value = 0.17;
    energy.value = 0;
    touch.value = null;
  }
}

/// 挂在 MaterialApp.builder 上的全局光感运行时：
/// - 低频驱动相位（默认 ~25fps，够顺滑且省电）
/// - 监听全屏指针，把落点/滑动变成背景光晕，并透过玻璃被模糊折射出来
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
  Timer? _timer;
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant MjLiquidRuntime oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animationsEnabled != widget.animationsEnabled ||
        oldWidget.glowEnabled != widget.glowEnabled ||
        oldWidget.tickMs != widget.tickMs) {
      _timer?.cancel();
      _timer = null;
      if (!widget.glowEnabled) {
        _holding = false;
        MjLiquidClock.energy.value = 0;
      }
      _start();
    }
  }

  void _start() {
    if (!widget.animationsEnabled || !widget.glowEnabled) {
      if (!widget.animationsEnabled) MjLiquidClock.phase.value = 0.17;
      return;
    }
    _timer = Timer.periodic(Duration(milliseconds: widget.tickMs), (_) => _tick());
  }

  void _tick() {
    final dt = widget.tickMs / 1000.0;
    // 约 34 秒走完一轮；很慢的呼吸感，不会让人分心。
    var p = MjLiquidClock.phase.value + dt / 34.0;
    if (p >= 1) p -= 1;
    MjLiquidClock.phase.value = p;

    final cur = MjLiquidClock.energy.value;
    final target = _holding ? 1.0 : 0.0;
    double next;
    if (target > cur) {
      next = cur + (target - cur) * 0.38;
    } else {
      next = cur * 0.78;
    }
    if (next < 0.008) next = 0;
    if ((next - cur).abs() > 0.001 || (next == 0 && cur != 0)) {
      MjLiquidClock.energy.value = next;
    }
  }

  Size? _screenSize() {
    final mq = MediaQuery.maybeOf(context);
    if (mq != null) return mq.size;
    try {
      final view = View.of(context);
      return view.physicalSize / view.devicePixelRatio;
    } catch (_) {
      return null;
    }
  }

  void _point(PointerEvent e) {
    if (!widget.glowEnabled) return;
    final size = _screenSize();
    if (size == null || size.width <= 0 || size.height <= 0) return;
    _holding = true;
    final p = Offset(
      _c01(e.position.dx / size.width),
      _c01(e.position.dy / size.height),
    );
    MjLiquidClock.touch.value = p;
    // 按下立即起光，不等下一次 tick
    if (MjLiquidClock.energy.value < 0.16) {
      MjLiquidClock.energy.value = 0.16;
    }
  }

  void _release(PointerEvent e) {
    _holding = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _holding = false;
    MjLiquidClock.energy.value = 0;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.glowEnabled) return widget.child;
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: _point,
      onPointerMove: _point,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: widget.child,
    );
  }
}

// ===========================================================================
// 沉浸光场背景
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
              painter: MjImmersiveLightPainter(perf: perf),
              child: const SizedBox.expand(),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// 深墨底 + 游动柔光 + 焦散光丝 + 手指暖光 + 暗角。
class MjImmersiveLightPainter extends CustomPainter {
  MjImmersiveLightPainter({required this.perf})
      : super(repaint: MjLiquidClock.frame);

  final PerfFlags perf;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    if (kNoEffectsBuild) {
      // 32 位无特效版：仅保留纯色深墨/宣纸底，不绘制游动柔光、焦散与触摸光晕。
      canvas.drawRect(Offset.zero & size, Paint()..color = MjColors.inkDeepest);
      return;
    }
    if (MjColors.isLight) {
      _paintLight(canvas, size);
      return;
    }
    final rect = Offset.zero & size;
    final live = perf.animationsEnabled && perf.glowEnabled;
    final a = live ? MjLiquidClock.phase.value * math.pi * 2 : 0.42;
    final s = perf.glowEnabled ? (0.55 + 0.45 * perf.effectiveStrength) : 0.55;

    // ── 0. 深墨底：对角线冷暖黑，不是纯黑 ──
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B0806), Color(0xFF100B08), Color(0xFF070504)],
          stops: [0.0, 0.46, 1.0],
        ).createShader(rect),
    );

    // ── 1. 五层游动柔光（加色混合，低饱和弱对比）──
    _blob(
      canvas,
      Offset(w * (0.16 + 0.10 * math.sin(a)), h * (0.14 + 0.07 * math.cos(a * 0.8))),
      w * 0.88,
      h * 0.48,
      const Color(0xFFD9B877),
      0.20 * s,
    );
    _blob(
      canvas,
      Offset(w * (0.94 + 0.09 * math.sin(a + 2.1)), h * (0.40 + 0.10 * math.cos(a * 1.07))),
      w * 0.78,
      h * 0.40,
      const Color(0xFFA86243),
      0.17 * s,
    );
    _blob(
      canvas,
      Offset(w * (0.06 + 0.12 * math.cos(a * 0.72 + 1.0)), h * (0.86 + 0.06 * math.sin(a + 1.4))),
      w * 0.82,
      h * 0.40,
      const Color(0xFF3E725F),
      0.15 * s,
    );
    _blob(
      canvas,
      Offset(w * (0.88 + 0.08 * math.sin(a * 0.9 + 3.0)), h * (0.88 + 0.08 * math.cos(a * 0.82 + 2.0))),
      w * 0.68,
      h * 0.34,
      const Color(0xFFB2766E),
      0.11 * s,
    );
    _blob(
      canvas,
      Offset(w * (0.56 + 0.22 * math.sin(a * 0.58)), h * (0.28 + 0.12 * math.cos(a * 0.51))),
      w * 1.05,
      w * 0.27,
      const Color(0xFFF4E4C6),
      0.075 * s,
    );

    // ── 2. 斜向焦散光丝：像光穿过玻璃边缘后的水纹 ──
    if (perf.glowEnabled) {
      final strand = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..blendMode = BlendMode.plus
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 1.6)
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            const Color(0xFFF4E4C6).withValues(alpha: 0.12 * s),
            const Color(0xFFD9B877).withValues(alpha: 0.17 * s),
            Colors.transparent,
          ],
          stops: const [0.0, 0.28, 0.62, 1.0],
        ).createShader(rect);
      for (var i = 0; i < 3; i++) {
        final yy = h * (0.30 + 0.19 * i) + 18 * math.sin(a + i * 1.7);
        final p = Path()
          ..moveTo(-w * 0.08, yy)
          ..cubicTo(
            w * 0.24,
            yy - 46 - 20 * math.sin(a * 0.7 + i),
            w * 0.62,
            yy + 42 + 18 * math.cos(a * 0.8 + i),
            w * 1.08,
            yy - 12,
          );
        canvas.drawPath(p, strand);
      }
    }

    // ── 3. 手指光晕：按下的位置亮起一团暖光，透过玻璃被模糊折射 ──
    final energy = perf.glowEnabled ? _c01(MjLiquidClock.energy.value) : 0.0;
    final touch = MjLiquidClock.touch.value;
    if (energy > 0.01 && touch != null) {
      final c = Offset(touch.dx * w, touch.dy * h);
      final rad = math.max(w, h) * 0.56;
      canvas.drawCircle(
        c,
        rad,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF1D9).withValues(alpha: 0.22 * energy),
              const Color(0xFFE4C47F).withValues(alpha: 0.11 * energy),
              Colors.transparent,
            ],
            stops: const [0.0, 0.34, 1.0],
          ).createShader(Rect.fromCircle(center: c, radius: rad)),
      );
      // 两圈极淡的菲涅尔光环
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = const Color(0xFFFFF1D9).withValues(alpha: 0.12 * energy);
      canvas.drawCircle(c, 58 + 46 * (1 - energy), ring);
      canvas.drawCircle(
        c,
        104 + 72 * (1 - energy),
        ring..color = const Color(0xFFE4C47F).withValues(alpha: 0.06 * energy),
      );
    }

    // ── 4. 暗角：保证上方文字始终有足够对比 ──
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x55000000),
            Color(0x00000000),
            Color(0x00000000),
            Color(0x77000000),
          ],
          stops: [0.0, 0.18, 0.70, 1.0],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.15),
          radius: 1.12,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.26)],
          stops: const [0.58, 1.0],
        ).createShader(rect),
    );

    // ── 5. 朱丝栏暗纹：保留墨荆纸张的秩序感，极淡不抢光 ──
    final line = Paint()
      ..strokeWidth = 0.6
      ..color = const Color(0x0AC8A96A);
    for (var i = 1; i < 4; i++) {
      final x = w * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, h), line);
    }
  }

  /// 白色 + 淡灰主题：纸白底 + 淡灰柔光，不叠暗角、不加金色粒子。
  void _paintLight(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final live = perf.animationsEnabled && perf.glowEnabled;
    final a = live ? MjLiquidClock.phase.value * math.pi * 2 : 0.42;
    final s = perf.glowEnabled ? (0.55 + 0.45 * perf.effectiveStrength) : 0.55;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            Color(0xFFF5F6F6),
            Color(0xFFEDEFEF),
            Color(0xFFE2E6E7),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    _lightBlob(
      canvas,
      Offset(w * (0.18 + 0.08 * math.sin(a)), h * (0.15 + 0.06 * math.cos(a * 0.8))),
      w * 0.88,
      h * 0.46,
      const Color(0xFFC3C8CC),
      0.50 * s,
    );
    _lightBlob(
      canvas,
      Offset(w * (0.94 + 0.06 * math.sin(a + 2.1)), h * (0.38 + 0.09 * math.cos(a * 1.07))),
      w * 0.78,
      h * 0.40,
      const Color(0xFFD3D7DA),
      0.52 * s,
    );
    _lightBlob(
      canvas,
      Offset(w * (0.08 + 0.10 * math.cos(a * 0.72 + 1.0)), h * (0.88 + 0.04 * math.sin(a + 1.4))),
      w * 0.82,
      h * 0.38,
      const Color(0xFFDDE0E2),
      0.46 * s,
    );
    _lightBlob(
      canvas,
      Offset(w * (0.55 + 0.18 * math.sin(a * 0.58)), h * (0.25 + 0.10 * math.cos(a * 0.51))),
      w * 1.02,
      w * 0.27,
      Colors.white,
      0.52 * s,
    );

    if (perf.glowEnabled) {
      final strand = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 1.4)
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.34 * s),
            const Color(0xFFCFD1D3).withValues(alpha: 0.12 * s),
            Colors.transparent,
          ],
          stops: const [0.0, 0.28, 0.62, 1.0],
        ).createShader(rect);
      for (var i = 0; i < 3; i++) {
        final yy = h * (0.30 + 0.19 * i) + 16 * math.sin(a + i * 1.7);
        final path = Path()
          ..moveTo(-w * 0.08, yy)
          ..cubicTo(
            w * 0.24,
            yy - 42 - 18 * math.sin(a * 0.7 + i),
            w * 0.62,
            yy + 38 + 16 * math.cos(a * 0.8 + i),
            w * 1.08,
            yy - 10,
          );
        canvas.drawPath(path, strand);
      }
    }

    final energy = perf.glowEnabled ? _c01(MjLiquidClock.energy.value) : 0.0;
    final touch = MjLiquidClock.touch.value;
    if (energy > 0.01 && touch != null) {
      final c = Offset(touch.dx * w, touch.dy * h);
      final rad = math.max(w, h) * 0.52;
      canvas.drawCircle(
        c,
        rad,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.42 * energy),
              const Color(0xFFD8DADC).withValues(alpha: 0.18 * energy),
              Colors.transparent,
            ],
            stops: const [0.0, 0.36, 1.0],
          ).createShader(Rect.fromCircle(center: c, radius: rad)),
      );
    }

    final line = Paint()
      ..strokeWidth = 0.6
      ..color = const Color(0x16757A7E);
    for (var i = 1; i < 4; i++) {
      final x = w * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, h), line);
    }
  }

  void _lightBlob(
    Canvas canvas,
    Offset center,
    double rx,
    double ry,
    Color color,
    double alpha,
  ) {
    if (rx <= 0 || ry <= 0 || alpha <= 0) return;
    final aa = _c01(alpha);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.0, ry / rx);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: aa),
          color.withValues(alpha: aa * 0.42),
          color.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.46, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: rx));
    canvas.drawCircle(Offset.zero, rx, paint);
    canvas.restore();
  }

  void _blob(
    Canvas canvas,
    Offset center,
    double rx,
    double ry,
    Color color,
    double alpha,
  ) {
    if (rx <= 0 || ry <= 0 || alpha <= 0) return;
    final aa = _c01(alpha);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.0, ry / rx);
    final paint = Paint()
      ..blendMode = BlendMode.plus
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: aa),
          color.withValues(alpha: aa * 0.42),
          color.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.46, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: rx));
    canvas.drawCircle(Offset.zero, rx, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MjImmersiveLightPainter old) =>
      old.perf.tier != perf.tier ||
      old.perf.effectiveStrength != perf.effectiveStrength ||
      old.perf.glowEnabled != perf.glowEnabled;
}

// ===========================================================================
// 液态玻璃面板
// ===========================================================================

/// 全屏二级页毛玻璃底膜：铺在沉浸光场之上、页面内容之下。
///
/// 与卡片玻璃共用同一套强度/圆角/色散参数，但面层更清透：
/// 实时模糊后方光场 → 暖墨染色 → 顶左镜面高光 → 缓慢斜向焦散光带 →
/// 底边内阴影 → 色散细边。所有使用 [MjPageShell] 或 MjAmbientBackdrop(glass: true)
/// 的二级页面都会自动获得这层全页毛玻璃，不必逐页重复实现。
class MjFrostedPageLayer extends StatelessWidget {
  const MjFrostedPageLayer({super.key});

  @override
  Widget build(BuildContext context) {
    if (kNoEffectsBuild) return const SizedBox.shrink();
    final perf = MjPerfScope.of(context);
    final light = MjColors.isLight;
    final fx = perf.glassFxEnabled ? perf.effectiveStrength : 0.0;
    final radius = (perf.glass.radius + 4).clamp(18.0, 34.0);
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    final inner = DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light ? [
            const Color(0xFFFDFEFE).withValues(alpha: 0.94),
            const Color(0xFFF8FAFA).withValues(alpha: 0.88),
            const Color(0xFFF2F4F4).withValues(alpha: 0.84),
            const Color(0xFFEAEDEE).withValues(alpha: 0.86),
          ] : [
            const Color(0xFFFFF1D9).withValues(alpha: 0.075 + 0.045 * fx),
            const Color(0xFFC8A96A).withValues(alpha: 0.032 + 0.025 * fx),
            const Color(0xFF0B0806).withValues(alpha: 0.075),
            const Color(0xFF070504).withValues(alpha: 0.17),
          ],
          stops: const [0.0, 0.22, 0.58, 1.0],
        ),
      ),
      child: CustomPaint(
        painter: MjFrostedPagePainter(
          radius: radius,
          strength: fx,
          dispersion: perf.glass.dispersion,
          live: perf.animationsEnabled && perf.glowEnabled,
          highlight: perf.glassHighlight,
        ),
        child: const SizedBox.expand(),
      ),
    );

    Widget pane = ClipPath(
      clipper: ShapeBorderClipper(shape: shape, textDirection: TextDirection.ltr),
      child: perf.blurEnabled
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: perf.blurSigma * 0.9,
                sigmaY: perf.blurSigma * 0.9,
              ),
              child: inner,
            )
          : inner,
    );

    if (perf.shadowsEnabled) {
      pane = DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          shadows: light ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 24,
              offset: const Offset(0, 10),
              spreadRadius: -8,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.035),
              blurRadius: 30,
              offset: const Offset(0, 3),
              spreadRadius: -14,
            ),
          ] : [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 26,
              offset: const Offset(0, 12),
              spreadRadius: -8,
            ),
            BoxShadow(
              color: const Color(0xFFE4C47F).withValues(alpha: 0.055 * (0.4 + 0.6 * fx)),
              blurRadius: 34,
              offset: const Offset(0, 4),
              spreadRadius: -14,
            ),
          ],
        ),
        child: pane,
      );
    }

    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, 3, 7, 6),
        child: pane,
      ),
    );
  }
}

/// 全页毛玻璃的光学画笔：高光边、色散棱边、焦散光带与底部厚度阴影。
class MjFrostedPagePainter extends CustomPainter {
  MjFrostedPagePainter({
    required this.radius,
    required this.strength,
    required this.dispersion,
    required this.live,
    required this.highlight,
  }) : super(repaint: live ? MjLiquidClock.frame : null);

  final double radius;
  final double strength;
  final double dispersion;
  final bool live;
  final double highlight;

  @override
  void paint(Canvas canvas, Size size) {
    if (kNoEffectsBuild) return;
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final path = shape.getOuterPath(rect, textDirection: TextDirection.ltr);
    final s = _c01(strength);
    final d = _c01(dispersion);
    final hi = _c01(highlight);
    final light = MjColors.isLight;

    canvas.save();
    canvas.clipPath(path);

    // ① 顶部镜面柔光 + 底部厚度内阴影
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [
            Colors.white.withValues(alpha: (light ? 0.26 : 0.07) * hi),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.center,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: (light ? 0.045 : 0.22) * s),
          ],
          stops: const [0.68, 1.0],
        ).createShader(rect),
    );

    // ② 左上 → 右下的大面积折射亮面（玻璃厚度感）
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light ? [
            Colors.white.withValues(alpha: 0.38 * hi),
            Colors.transparent,
            Colors.transparent,
            const Color(0xFFD8DADC).withValues(alpha: 0.14 * hi),
          ] : [
            const Color(0xFFFFF3DD).withValues(alpha: 0.08 * hi),
            Colors.transparent,
            Colors.transparent,
            const Color(0xFFE4C47F).withValues(alpha: 0.05 * hi),
          ],
          stops: const [0.0, 0.34, 0.70, 1.0],
        ).createShader(rect),
    );

    // ③ 缓慢扫过的斜向焦散光带（仅高画质/动画开启时移动）
    if (live && s > 0.05) {
      final phase = MjLiquidClock.phase.value;
      final pos = (phase * 1.8 + 0.12) % 1.0;
      final bandW = size.width * 0.42;
      canvas.save();
      canvas.translate(size.width * (pos * 1.3 - 0.35), size.height * 0.42);
      canvas.rotate(-0.62);
      final bandRect = Rect.fromCenter(
        center: Offset.zero,
        width: bandW,
        height: size.height * 1.6,
      );
      canvas.drawRect(
        bandRect,
        Paint()
          ..shader = LinearGradient(
            colors: light ? [
              Colors.transparent,
              Colors.white.withValues(alpha: 0.22 * s),
              const Color(0xFFD9DBDD).withValues(alpha: 0.08 * s),
              Colors.transparent,
            ] : [
              Colors.transparent,
              Colors.white.withValues(alpha: 0.035 * s),
              const Color(0xFFFFE9C4).withValues(alpha: 0.055 * s),
              Colors.transparent,
            ],
            stops: const [0.0, 0.40, 0.56, 1.0],
          ).createShader(bandRect),
      );
      canvas.restore();
    }

    // ④ 色散棱边：金 → 玫瑰 → 玉青极细弧
    if (s > 0.02 && d > 0.01) {
      final rimAlpha = _c01((0.22 + 0.20 * hi) * d);
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..shader = SweepGradient(
          startAngle: -0.7,
          endAngle: 5.58,
          colors: light ? [
            const Color(0xFF8F969C).withValues(alpha: rimAlpha),
            const Color(0xFFB4B8BC).withValues(alpha: rimAlpha * 0.58),
            const Color(0xFFD8DADC).withValues(alpha: rimAlpha * 0.50),
            Colors.transparent,
            const Color(0xFF8F969C).withValues(alpha: rimAlpha * 0.75),
          ] : [
            const Color(0xFFFFE7B6).withValues(alpha: rimAlpha),
            const Color(0xFFFFC4B2).withValues(alpha: rimAlpha * 0.58),
            const Color(0xFFB9E6D2).withValues(alpha: rimAlpha * 0.50),
            Colors.transparent,
            const Color(0xFFFFE7B6).withValues(alpha: rimAlpha * 0.75),
          ],
          stops: const [0.0, 0.20, 0.38, 0.70, 1.0],
        ).createShader(rect);
      canvas.drawPath(path, rim);
    }

    // ⑤ 内缘柔光
    if (s > 0.02) {
      final innerGlow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 4)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light ? [
            Colors.black.withValues(alpha: 0.03 * s),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.015 * s),
          ] : [
            Colors.white.withValues(alpha: 0.13 * s),
            Colors.white.withValues(alpha: 0.02 * s),
            Colors.transparent,
            Colors.white.withValues(alpha: 0.03 * s),
          ],
          stops: const [0.0, 0.32, 0.66, 1.0],
        ).createShader(rect);
      canvas.drawPath(path, innerGlow);
    }

    canvas.restore();

    // ⑥ 外缘 1.2px 镜面高光线（顶左亮、右下淡）
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: light ? [
          const Color(0xFFA5ABB0).withValues(alpha: 0.26 + 0.20 * hi),
          const Color(0xFFC8CCCF).withValues(alpha: 0.20 + 0.16 * hi),
          const Color(0xFFDDDEE0).withValues(alpha: 0.20),
        ] : [
          const Color(0xFFFFF3DD).withValues(alpha: 0.20 + 0.24 * hi),
          const Color(0xFFC8A96A).withValues(alpha: 0.12 + 0.10 * hi),
          const Color(0xFFFFF3DD).withValues(alpha: 0.06),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(rect);
    canvas.drawPath(path, edge);
  }

  @override
  bool shouldRepaint(covariant MjFrostedPagePainter old) =>
      old.radius != radius ||
      old.strength != strength ||
      old.dispersion != dispersion ||
      old.live != live ||
      old.highlight != highlight;
}

/// 液态玻璃面板：全应用卡片的唯一材质实现。
class MjGlassPanel extends StatefulWidget {
  const MjGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s6),
    this.radius = MjRadius.outer,
    this.onTap,
    this.tint,
    this.tinted = false,
    this.live = true,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  /// 20% 核心数据卡内部的淡彩（不传则用暖金）
  final Color? tint;
  final bool tinted;
  final bool live;
  final String? semanticLabel;

  @override
  State<MjGlassPanel> createState() => _MjGlassPanelState();
}

class _MjGlassPanelState extends State<MjGlassPanel> {
  bool _pressed = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  late final Listenable _repaint =
      Listenable.merge([MjLiquidClock.frame, _pointer]);

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (widget.onTap == null) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final l = box.globalToLocal(e.position);
      _pointer.value = Offset(
        _c01(l.dx / box.size.width),
        _c01(l.dy / box.size.height),
      );
    }
    setState(() => _pressed = true);
  }

  void _move(PointerMoveEvent e) {
    if (widget.onTap == null || !_pressed) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final l = box.globalToLocal(e.position);
      _pointer.value = Offset(
        _c01(l.dx / box.size.width),
        _c01(l.dy / box.size.height),
      );
    }
  }

  void _up(PointerEvent e) {
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final perf = MjPerfScope.of(context);
    final r = (widget.radius == MjRadius.outer
            ? perf.glass.radius
            : widget.radius)
        .clamp(10.0, 36.0);
    final fx = perf.glassFxEnabled ? perf.effectiveStrength : 0.0;
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(r),
    );
    final rawTint = (widget.tint ?? MjColors.liquidGold).withValues(alpha: 1);
    final faceAlpha = perf.glassFaceAlpha;
    final light = MjColors.isLight;
    // 水墨主题里墨色只作字与主按钮；卡片淡彩光晕改为淡墨灰，避免把白纸压脏。
    final tintColor = light
        ? Color.lerp(rawTint, Colors.white, 0.62)!.withValues(alpha: 1)
        : rawTint;
    final warm = light ? const Color(0xFFFFFFFF) : const Color(0xFF17110C);
    final deep = light ? const Color(0xFFF2F4F5) : const Color(0xFF0A0705);
    final topColor = Color.lerp(warm, tintColor, widget.tinted ? (light ? 0.04 : 0.16) : (light ? 0.02 : 0.035))!;

    final inner = Container(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light
              ? [
                  topColor.withValues(alpha: 0.97),
                  warm.withValues(alpha: 0.94),
                  deep.withValues(alpha: 0.92),
                ]
              : [
                  topColor.withValues(alpha: _c01(faceAlpha + 0.05)),
                  warm.withValues(alpha: _c01(faceAlpha)),
                  deep.withValues(alpha: _c01(faceAlpha + 0.12)),
                ],
          stops: const [0.0, 0.46, 1.0],
        ),
      ),
      child: Stack(
        children: [
          if (!kNoEffectsBuild && widget.tinted)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: shape,
                    gradient: RadialGradient(
                      center: const Alignment(-0.75, -0.85),
                      radius: 1.45,
                      colors: [
                        tintColor.withValues(
                          alpha: _c01((light ? 0.035 + 0.03 * fx : 0.10 + 0.12 * fx) * (widget.tinted ? 1.0 : 0.4)),
                        ),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          if (!kNoEffectsBuild)
            Positioned.fill(
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: _pressed ? 1.0 : 0.0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  builder: (context, pressGlow, _) => CustomPaint(
                    painter: MjGlassSpecularPainter(
                      radius: r,
                      strength: fx,
                      dispersion: perf.glass.dispersion,
                      tint: tintColor,
                      live: widget.live && perf.animationsEnabled,
                      pointer: _pointer,
                      press: pressGlow,
                      repaint: _repaint,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          Padding(padding: widget.padding, child: widget.child),
        ],
      ),
    );

    Widget clipped = ClipPath(
      clipper: ShapeBorderClipper(
        shape: shape,
        textDirection: TextDirection.ltr,
      ),
      child: perf.blurEnabled
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: perf.blurSigma,
                sigmaY: perf.blurSigma,
              ),
              child: inner,
            )
          : inner,
    );

    final shadows = perf.shadowsEnabled
        ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: light ? 0.08 : 0.30),
              blurRadius: light ? 22 : 28,
              offset: Offset(0, light ? 10 : 14),
              spreadRadius: -6,
            ),
            BoxShadow(
              color: (light ? const Color(0xFF7D848B) : tintColor).withValues(
                alpha: _c01((light ? 0.10 : (widget.tinted ? 0.16 : 0.08)) * (0.45 + 0.55 * fx)),
              ),
              blurRadius: 34,
              offset: const Offset(0, 8),
              spreadRadius: -10,
            ),
          ]
        : null;

    Widget body = DecoratedBox(
      decoration: ShapeDecoration(shape: shape, shadows: shadows),
      child: clipped,
    );

    // 点击手势必须包在卡片内容外层，不能用 Positioned.fill 盖在内容上方：
    // 覆盖层会抢走卡片内删除图标/按钮的点击（主页排盘记录删除失效即由此引起）。
    if (widget.onTap != null) {
      body = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(r),
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap?.call();
          },
          splashColor: light ? const Color(0x14666D74) : const Color(0x17FFF1D9),
          highlightColor: Colors.transparent,
          child: body,
        ),
      );
    }

    if (widget.onTap != null &&
        perf.pressScaleEnabled &&
        perf.animationsEnabled) {
      body = AnimatedScale(
        scale: _pressed ? perf.pressScale : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: body,
      );
    }

    if (widget.onTap == null) return body;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: Listener(
        behavior: HitTestBehavior.deferToChild,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: body,
      ),
    );
  }
}

/// 玻璃光学画笔：镜面高光、色散棱边、内阴影、移动焦散、按压折射亮斑。
class MjGlassSpecularPainter extends CustomPainter {
  MjGlassSpecularPainter({
    required this.radius,
    required this.strength,
    required this.dispersion,
    required this.tint,
    required this.live,
    this.pointer,
    this.press = 0,
    super.repaint,
  });

  final double radius;
  final double strength;
  final double dispersion;
  final Color tint;
  final bool live;
  final ValueNotifier<Offset?>? pointer;
  final double press;

  @override
  void paint(Canvas canvas, Size size) {
    if (kNoEffectsBuild) return;
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final rr = math.min(radius, math.min(size.width, size.height) / 2);
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(rr),
    );
    final path = shape.getOuterPath(rect, textDirection: TextDirection.ltr);
    final s = _c01(strength);
    final d = _c01(dispersion);
    final light = MjColors.isLight;

    canvas.save();
    canvas.clipPath(path);

    // ── 1. 边缘折射光晕（玻璃厚度，只在内侧）──
    if (s > 0.02) {
      final edgeGlow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 5)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: light ? [
            Colors.black.withValues(alpha: 0.04 * s),
            Colors.black.withValues(alpha: 0.012 * s),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.015 * s),
          ] : [
            Colors.white.withValues(alpha: 0.15 * s),
            Colors.white.withValues(alpha: 0.025 * s),
            Colors.transparent,
            Colors.white.withValues(alpha: 0.03 * s),
          ],
          stops: const [0.0, 0.30, 0.66, 1.0],
        ).createShader(rect);
      canvas.drawPath(path, edgeGlow);

      // ── 2. 顶部内反光 + 底部厚度内阴影 ──
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [
              Colors.white.withValues(alpha: (light ? 0.32 : 0.075) * s),
              Colors.transparent,
            ],
          ).createShader(rect),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.center,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: (light ? 0.04 : 0.24) * s),
            ],
            stops: const [0.62, 1.0],
          ).createShader(rect),
      );

      // ── 3. 沿对角线缓慢扫过的焦散光带 ──
      if (live && s > 0.08) {
        final phase = MjLiquidClock.phase.value;
        final seed = ((size.width * 0.013 + size.height * 0.007) % 1.0);
        final pos = (phase * 2.6 + seed) % 1.0;
        final alpha = 0.085 * s * (0.55 + 0.45 * d);
        canvas.save();
        canvas.translate(size.width * pos, 0);
        canvas.rotate(-0.42);
        final band = Paint()
          ..shader = LinearGradient(
            colors: light ? [
              Colors.transparent,
              Colors.white.withValues(alpha: alpha * 1.3),
              const Color(0xFFD8DADC).withValues(alpha: alpha * 0.45),
              Colors.transparent,
            ] : [
              Colors.transparent,
              Colors.white.withValues(alpha: alpha),
              const Color(0xFFFFE9C4).withValues(alpha: alpha * 0.55),
              Colors.transparent,
            ],
            stops: const [0.0, 0.42, 0.55, 1.0],
          ).createShader(
            Rect.fromCenter(
              center: Offset(0, size.height * 0.5),
              width: size.width * 0.42,
              height: size.height * 2.0,
            ),
          );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(0, size.height * 0.5),
            width: size.width * 0.42,
            height: size.height * 2.0,
          ),
          band,
        );
        canvas.restore();
      }
    }

    // 低档位也保留一抹很淡的顶部反光，保持玻璃感
    if (s <= 0.02) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [
              Colors.white.withValues(alpha: light ? 0.18 : 0.05),
              Colors.transparent,
            ],
          ).createShader(rect),
      );
    }

    // ── 4. 手指按压处的折射亮斑（随手指移动）──
    final ptr = pointer?.value;
    final glow = _c01(press);
    if (glow > 0.01 && ptr != null) {
      final c = Offset(ptr.dx * size.width, ptr.dy * size.height);
      final rad = math.max(size.width, size.height) * 0.58;
      canvas.drawCircle(
        c,
        rad,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: light ? [
              Colors.white.withValues(alpha: 0.24 * glow),
              const Color(0xFF8F969C).withValues(alpha: 0.08 * glow),
              Colors.transparent,
            ] : [
              Colors.white.withValues(alpha: 0.16 * glow),
              tint.withValues(alpha: 0.10 * glow),
              Colors.transparent,
            ],
            stops: const [0.0, 0.36, 1.0],
          ).createShader(Rect.fromCircle(center: c, radius: rad)),
      );
      canvas.drawCircle(
        c,
        24 + 16 * glow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = (light ? const Color(0xFF8F969C) : Colors.white).withValues(alpha: 0.16 * glow),
      );
    }

    canvas.restore();

    // ── 5. 色散棱边（金 → 玫瑰 → 玉青的极细弧）──
    if (s > 0.02 && d > 0.01) {
      final rimAlpha = _c01(0.26 * s * d);
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..shader = SweepGradient(
          startAngle: -0.6,
          endAngle: 5.68,
          colors: light ? [
            const Color(0xFF8F969C).withValues(alpha: rimAlpha),
            const Color(0xFFB4B8BC).withValues(alpha: rimAlpha * 0.62),
            const Color(0xFFD8DADC).withValues(alpha: rimAlpha * 0.55),
            Colors.transparent,
            const Color(0xFF8F969C).withValues(alpha: rimAlpha * 0.8),
          ] : [
            const Color(0xFFFFE7B6).withValues(alpha: rimAlpha),
            const Color(0xFFFFC4B2).withValues(alpha: rimAlpha * 0.62),
            const Color(0xFFB9E6D2).withValues(alpha: rimAlpha * 0.55),
            Colors.transparent,
            const Color(0xFFFFE7B6).withValues(alpha: rimAlpha * 0.8),
          ],
          stops: const [0.0, 0.18, 0.36, 0.68, 1.0],
        ).createShader(rect);
      canvas.drawPath(path, rim);
    }

    // ── 6. 顶边 + 左边 1.5px 镜面高光（clip 内只露出内侧一半）──
    final hiAlpha = _c01(0.46 + 0.34 * s);
    final hi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: light ? [
          Colors.white.withValues(alpha: hiAlpha),
          const Color(0xFFD5D8DA).withValues(alpha: hiAlpha * 0.34),
          const Color(0xFFE2E4E6).withValues(alpha: hiAlpha * 0.18),
          Colors.transparent,
        ] : [
          Colors.white.withValues(alpha: hiAlpha),
          const Color(0xFFFFF3DD).withValues(alpha: hiAlpha * 0.34),
          const Color(0xFFF5E7C8).withValues(alpha: hiAlpha * 0.10),
          Colors.transparent,
        ],
        stops: const [0.0, 0.22, 0.50, 0.78],
      ).createShader(rect);
    canvas.drawPath(path, hi);

    // 左上角一点高光耀斑
    if (s > 0.15) {
      final spot = Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: (light ? 0.22 : 0.10) * s),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(rr * 0.85, rr * 0.65),
            radius: rr * 2.4,
          ),
        );
      canvas.save();
      canvas.clipPath(path);
      canvas.drawRect(rect, spot);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant MjGlassSpecularPainter old) =>
      old.radius != radius ||
      old.strength != strength ||
      old.dispersion != dispersion ||
      old.tint != tint ||
      old.live != live ||
      old.press != press ||
      old.pointer != pointer;
}

/// 液态玻璃底部面板容器：透明背景 + 浮起玻璃卡片。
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
    this.radius = 30,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        8,
        0,
        8,
        8 + MediaQuery.of(context).viewPadding.bottom * 0.2,
      ),
      child: SizedBox(
        width: double.infinity,
        child: MjGlassPanel(
          radius: radius,
          padding: padding,
          tinted: false,
          child: child,
        ),
      ),
    );
  }
}

/// 供其它组件复用的玻璃按压包装：带触觉反馈、缩放与手指位置跟踪。
class MjPressable extends StatefulWidget {
  const MjPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.97,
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
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutBack,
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