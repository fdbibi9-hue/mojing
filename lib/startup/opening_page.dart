/// 开屏 + 检查更新 + 进入。
///
/// 墨金仪轨：深墨底上金墨落滴、流金水纹与罗盘刻度依次展开；
/// 水墨仪轨：纸白底上墨笔圆相、远山淡影与朱砂小印依次浮现。
/// 全部为轻量 CustomPaint / 渐变，无外部图片、无转圈加载。
///
/// 更新检查与动画并行（资源热更在此时触发，全程不下载/安装 APK），
/// 两者都完成才放行（检查最长等 8 秒，失败回落当前/内置资源）。
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../ui_kit.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/app_state.dart';
import '../state/l10n.dart';
import '../update/app_updater.dart';
import '../update/hot_resource_reload.dart' show reloadHotResources;

/// 开屏页
class OpeningPage extends StatefulWidget {
  const OpeningPage({super.key, required this.onFinished});

  /// 进入主界面。由 `main.dart` 传入，开屏页自己不持有导航职责。
  final VoidCallback onFinished;

  @override
  State<OpeningPage> createState() => _OpeningPageState();
}

class _OpeningPageState extends State<OpeningPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _seal;
  late final Animation<double> _title;
  late final Animation<double> _subtitle;
  late final Animation<double> _status;

  UpdateStatus? _update;
  bool _animationDone = false;
  bool _updateStarted = false;
  bool _updateDone = false;
  bool _navigated = false;
  String _codeVersion = '';

  /// 检查最长等待时间：超过就带当前资源进
  static const Duration _updateTimeout = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: kNoEffectsBuild ? Duration.zero : MjMotion.opening,
    );
    _seal = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.00, 0.46, curve: Curves.easeOutCubic),
    );
    _title = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.24, 0.66, curve: Curves.easeOutCubic),
    );
    _subtitle = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.48, 0.82, curve: Curves.easeOutCubic),
    );
    _status = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.68, 0.94, curve: Curves.easeOutCubic),
    );

    if (kNoEffectsBuild) {
      // 32 位无特效版：跳过 3 秒开屏动效，直接展示静态完成态并立即检查资源更新。
      _animationDone = true;
      _c.value = 1.0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startUpdateCheck();
      });
    } else {
      _c.addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          _animationDone = true;
          // 开场动画播完后触发一次资源热更检查；「我的」页仍保留手动入口。
          _startUpdateCheck();
        }
      });
      _c.forward();
    }

    _loadCodeVersion();
  }

  Future<void> _loadCodeVersion() async {
    final version = await AppUpdater.instance.installedCodeVersion();
    if (!mounted) return;
    setState(() => _codeVersion = version);
  }

  Future<void> _startUpdateCheck() async {
    if (_updateStarted) return;
    _updateStarted = true;

    UpdateStatus? result;
    final runFuture = AppUpdater.instance.run(onStatus: (s) {
      if (mounted) setState(() => _update = s);
    });
    try {
      result = await runFuture.timeout(_updateTimeout);
    } on TimeoutException {
      result = const UpdateStatus(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '检查超时，使用当前资源进入',
        failureReason: 'timeout',
      );
      // 下载/校验/切换可能仍在后台继续：完成后重新载入热更内容，
      // 避免已经切到新目录、内存里却还是旧资源。
      unawaited(() async {
        try {
          final s = await runFuture;
          if (s.phase == UpdatePhase.ready || s.phase == UpdatePhase.upToDate) {
            await reloadHotResources();
          }
        } catch (_) {}
      }());
    } catch (e) {
      result = UpdateStatus(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '检查失败，使用当前资源进入',
        failureReason: e.toString(),
      );
    }

    // 资源包切完 current 后把热更内容载入（失败回落内置）。
    await reloadHotResources();

    if (!mounted) return;
    setState(() {
      _update = result;
      _updateDone = true;
    });
    _maybeEnter();
  }

  void _maybeEnter() {
    if (_navigated) return;
    if (!_animationDone || !_updateDone) return;
    _navigated = true;

    // 资源热更在开屏检查期间已完成下载/校验/切换，不提示安装安装包。
    // 让状态行"准备就绪"停留一瞬，避免闪一下就跳
    Future.delayed(const Duration(milliseconds: 240), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phase = _update?.phase ?? UpdatePhase.checking;
    final message = _update?.message ?? '正在检查更新';
    final progress = _update?.progress ?? 0.0;
    final ready = phase == UpdatePhase.idle ||
        phase == UpdatePhase.ready ||
        phase == UpdatePhase.upToDate ||
        phase == UpdatePhase.failed;

    return Scaffold(
      backgroundColor: MjColors.inkDeepest,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final p = _c.value;
          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  key: ValueKey(
                    MjColors.isLight ? 'opening-bg-light' : 'opening-bg-ink',
                  ),
                  painter: MjColors.isLight
                      ? _InkWashBackdropPainter(progress: p)
                      : _InkGoldBackdropPainter(progress: p),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    const Spacer(flex: 3),
                    // ── 罗盘光晕 + 墨印 ──
                    AnimatedBuilder(
                      animation: _seal,
                      builder: (_, __) => Opacity(
                        opacity: _seal.value,
                        child: Transform.scale(
                          scale: 0.88 + 0.12 * _seal.value,
                          child: MjColors.isLight
                              ? _InkWashEmblem(
                                  key: const ValueKey('opening-emblem-light'),
                                  t: _seal.value,
                                  spin: p,
                                )
                              : _InkGoldEmblem(
                                  key: const ValueKey('opening-emblem-ink'),
                                  t: _seal.value,
                                  spin: p,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    // ── 题字：墨　荆 ──
                    AnimatedBuilder(
                      animation: _title,
                      builder: (_, __) {
                        final t = _title.value;
                        return Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset(0, (1 - t) * 16),
                            child: ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (rect) => LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: MjColors.isLight
                                    ? [
                                        MjColors.textPrimary,
                                        MjColors.textSecondary,
                                        MjColors.amber,
                                        MjColors.textPrimary,
                                      ]
                                    : [
                                        MjColors.liquidPearl,
                                        MjColors.goldBright,
                                        MjColors.goldLine,
                                        MjColors.liquidPearl,
                                      ],
                                stops: [0.0, 0.36, 0.68, 1.0],
                              ).createShader(rect),
                              child: Text(
                                '墨　荆',
                                style: TextStyle(
                                  fontFamily: MjFont.serif,
                                  fontSize: 48,
                                  height: 1.16,
                                  letterSpacing: 5 + 5 * t,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    // ── 细金线 + 菱形饰 ──
                    AnimatedBuilder(
                      animation: _title,
                      builder: (_, __) {
                        final t = Curves.easeOutCubic.transform(
                          ((_title.value - 0.25) / 0.75).clamp(0.0, 1.0),
                        );
                        return Opacity(
                          opacity: t,
                          child: SizedBox(
                            width: 190 * t,
                            height: 12,
                            child: CustomPaint(painter: _OrnamentLinePainter()),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    // ── 副标题 + 版本 ──
                    AnimatedBuilder(
                      animation: _subtitle,
                      builder: (_, __) => Opacity(
                        opacity: _subtitle.value,
                        child: Column(
                          children: [
                            Text(
                              MjColors.isLight ? '东方术数 · 水墨之间' : '东方术数 · 墨荆',
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: MjFont.caption,
                                letterSpacing: 3.6,
                                color: MjColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: MjColors.goldLine.withValues(alpha: 0.26),
                                ),
                                color: MjColors.goldBright.withValues(alpha: 0.05),
                              ),
                              child: Text(
                                _codeVersion.isEmpty ? 'MOJING' : 'v$_codeVersion',
                                style: TextStyle(
                                  fontFamily: MjFont.sans,
                                  fontSize: 10,
                                  letterSpacing: 1.6,
                                  color: MjColors.textMuted,
                                  fontFeatures: MjFont.tabularNums,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Builder(
                      builder: (context) {
                        final badge = AppScope.maybeOf(context)?.vipBadge;
                        if (badge == null) return const SizedBox.shrink();
                        return AnimatedBuilder(
                          animation: _subtitle,
                          builder: (_, __) => Opacity(
                            opacity: _subtitle.value,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: MjColors.goldBright.withValues(alpha: 0.65)),
                                  color: MjColors.goldBright.withValues(alpha: 0.10),
                                  boxShadow: [
                                    BoxShadow(
                                      color: MjColors.goldBright.withValues(alpha: 0.18),
                                      blurRadius: 16,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      badge == 'SVIP' ? Icons.workspace_premium_rounded : Icons.diamond_rounded,
                                      size: 15,
                                      color: MjColors.goldBright,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      L10n.t('你是 $badge，尽显尊贵', 'You are $badge — enjoy the privilege'),
                                      key: const ValueKey('opening-vip-badge'),
                                      style: TextStyle(
                                        fontFamily: MjFont.serif,
                                        fontSize: 13,
                                        letterSpacing: 2.2,
                                        fontWeight: FontWeight.w600,
                                        color: MjColors.goldBright,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const Spacer(flex: 5),
                    // ── 底部进度与状态（无转圈）──
                    AnimatedBuilder(
                      animation: _status,
                      builder: (_, __) => Opacity(
                        opacity: _status.value,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: MjGrid.s8,
                          ),
                          child: Column(
                            children: [
                              SizedBox(
                                width: double.infinity,
                                height: 10,
                                child: CustomPaint(
                                  painter: _ProgressFiligreePainter(
                                    value: ready
                                        ? 1.0
                                        : (progress > 0.02
                                            ? progress.clamp(0.08, 0.94)
                                            : 0.18 + 0.10 * _c.value),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _StatusDot(active: !ready),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      message,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: MjFont.sans,
                                        fontSize: MjFont.tiny,
                                        color: MjColors.textSecondary,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// ── 墨金开场主徽：金墨落滴 + 流金水纹 + 双环星轨（不再使用大号「墨」字）──
class _InkGoldEmblem extends StatelessWidget {
  const _InkGoldEmblem({super.key, required this.t, required this.spin});

  final double t;
  final double spin;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 180,
      child: CustomPaint(painter: _InkGoldEmblemPainter(t: t, spin: spin)),
    );
  }
}

class _InkGoldEmblemPainter extends CustomPainter {
  const _InkGoldEmblemPainter({required this.t, required this.spin});

  final double t;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final reveal = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));

    // 柔光底晕
    canvas.drawCircle(
      c,
      78,
      Paint()
        ..shader = RadialGradient(
          colors: [
            MjColors.goldBright.withValues(alpha: 0.20 * reveal),
            MjColors.liquidCopper.withValues(alpha: 0.08 * reveal),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: 78)),
    );

    // 落滴涟漪：自中心向外扩散三圈
    for (var i = 0; i < 3; i++) {
      final phase = (spin * 2.2 + i * 0.28) % 1.0;
      final radius = 18 + phase * 58;
      final alpha = (1 - phase) * 0.28 * reveal;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = MjColors.goldBright.withValues(alpha: alpha),
      );
    }

    // 外环与刻度（缓慢旋转）
    final r = 74.0;
    final rot = spin * 0.55 - 1.1;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = MjColors.goldLine.withValues(alpha: 0.28 * reveal),
    );
    for (var i = 0; i < 36; i++) {
      final a = rot + i * math.pi * 2 / 36;
      final major = i % 3 == 0;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + d * (r - (major ? 8 : 4)),
        c + d * r,
        Paint()
          ..strokeWidth = major ? 1.2 : 0.7
          ..strokeCap = StrokeCap.round
          ..color = MjColors.goldBright.withValues(
            alpha: (major ? 0.58 : 0.26) * reveal,
          ),
      );
    }

    // 旋转金弧
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = MjColors.goldBright.withValues(alpha: 0.74 * reveal);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r - 1),
      rot + 0.5,
      1.05,
      false,
      arcPaint,
    );
    final starA = rot + 0.5 + 1.05;
    final sp = c + Offset(math.cos(starA), math.sin(starA)) * (r - 1);
    canvas.drawCircle(
      sp,
      6,
      Paint()
        ..color = MjColors.goldBright.withValues(alpha: 0.24 * reveal)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 5),
    );
    canvas.drawCircle(sp, 2.1, Paint()..color = MjColors.liquidPearl);

    // 中央三笔流金水纹：用 PathMetric 逐笔画出，不是静态大字
    final strokeW = 3.6;
    final paths = <Path>[
      Path()
        ..moveTo(c.dx - 26, c.dy - 22)
        ..cubicTo(c.dx - 14, c.dy - 32, c.dx - 10, c.dy - 4, c.dx - 20, c.dy + 22),
      Path()
        ..moveTo(c.dx, c.dy - 30)
        ..cubicTo(c.dx + 12, c.dy - 16, c.dx - 12, c.dy + 8, c.dx + 4, c.dy + 30),
      Path()
        ..moveTo(c.dx + 26, c.dy - 22)
        ..cubicTo(c.dx + 14, c.dy - 10, c.dx + 18, c.dy + 12, c.dx + 10, c.dy + 20),
    ];
    for (var i = 0; i < paths.length; i++) {
      final drawT = ((t - i * 0.12) / 0.7).clamp(0.0, 1.0);
      if (drawT <= 0) continue;
      final metrics = paths[i].computeMetrics().toList();
      if (metrics.isEmpty) continue;
      final part = metrics.first.extractPath(0, metrics.first.length * drawT);
      canvas.drawPath(
        part,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = strokeW + 4
          ..color = MjColors.goldBright.withValues(alpha: 0.12 * reveal)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 5),
      );
      canvas.drawPath(
        part,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = strokeW
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              MjColors.liquidPearl,
              MjColors.goldBright,
              const Color(0xFFC79E58),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: 34)),
      );
    }

    // 中心金核
    canvas.drawCircle(
      c,
      3.0 + 2.0 * math.sin(spin * math.pi * 2).abs(),
      Paint()
        ..color = MjColors.liquidPearl.withValues(alpha: 0.92 * reveal)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.5),
    );
  }

  @override
  bool shouldRepaint(covariant _InkGoldEmblemPainter old) =>
      old.t != t || old.spin != spin;
}

/// ── 水墨开场主徽：毛笔圆相 + 远山淡影 + 朱砂小印（与墨金版完全不同）──
class _InkWashEmblem extends StatelessWidget {
  const _InkWashEmblem({super.key, required this.t, required this.spin});

  final double t;
  final double spin;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 180,
      child: CustomPaint(painter: _InkWashEmblemPainter(t: t, spin: spin)),
    );
  }
}

class _InkWashEmblemPainter extends CustomPainter {
  const _InkWashEmblemPainter({required this.t, required this.spin});

  final double t;
  final double spin;

  static const Color _ink = Color(0xFF1B1F24);
  static const Color _inkSoft = Color(0xFF6B737A);
  static const Color _sealRed = Color(0xFF9C3B2C);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final reveal = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));

    // 淡墨晕染底
    canvas.drawCircle(
      c,
      82,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _inkSoft.withValues(alpha: 0.13 * reveal),
            _inkSoft.withValues(alpha: 0.04 * reveal),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: 82)),
    );

    // 圆相（Ensō）：两笔叠画，带飞白粗细变化
    final r = 63.0;
    final sweepT = ((t - 0.08) / 0.72).clamp(0.0, 1.0);
    if (sweepT > 0) {
      final startA = -1.9 + spin * 0.35;
      final totalA = math.pi * 1.88 * Curves.easeOutCubic.transform(sweepT);
      final circlePath = Path()
        ..addArc(Rect.fromCircle(center: c, radius: r), startA, totalA);
      final metrics = circlePath.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final part =
            metrics.first.extractPath(0, metrics.first.length * sweepT);
        canvas.drawPath(
          part,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 9.0
            ..color = _ink.withValues(alpha: 0.11 * reveal)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3),
        );
        canvas.drawPath(
          part,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 5.4
            ..color = _ink.withValues(alpha: 0.82 * reveal),
        );
        // 起笔顿点
        final start = c +
            Offset(math.cos(startA), math.sin(startA)) * r;
        canvas.drawCircle(
          start,
          4.6,
          Paint()..color = _ink.withValues(alpha: 0.78 * reveal),
        );
      }
    }

    // 圆内远山与两笔水纹
    final clip = Path()..addOval(Rect.fromCircle(center: c, radius: r - 7));
    canvas.save();
    canvas.clipPath(clip);
    final mountainT = ((t - 0.22) / 0.6).clamp(0.0, 1.0);
    if (mountainT > 0) {
      final baseY = c.dy + 26;
      final m = Path()
        ..moveTo(c.dx - 62, baseY)
        ..lineTo(c.dx - 36, baseY - 24 * mountainT)
        ..lineTo(c.dx - 20, baseY - 11 * mountainT)
        ..lineTo(c.dx + 2, baseY - 38 * mountainT)
        ..lineTo(c.dx + 22, baseY - 13 * mountainT)
        ..lineTo(c.dx + 40, baseY - 26 * mountainT)
        ..lineTo(c.dx + 62, baseY)
        ..close();
      canvas.drawPath(
        m,
        Paint()..color = _inkSoft.withValues(alpha: 0.17 * reveal),
      );
      final m2 = Path()
        ..moveTo(c.dx - 62, baseY + 2)
        ..lineTo(c.dx - 18, baseY - 10 * mountainT)
        ..lineTo(c.dx + 12, baseY - 4 * mountainT)
        ..lineTo(c.dx + 40, baseY - 15 * mountainT)
        ..lineTo(c.dx + 62, baseY + 2)
        ..close();
      canvas.drawPath(
        m2,
        Paint()..color = _ink.withValues(alpha: 0.13 * reveal),
      );
    }
    final waterT = ((t - 0.5) / 0.4).clamp(0.0, 1.0);
    if (waterT > 0) {
      for (var i = 0; i < 3; i++) {
        final yy = c.dy + 31 + i * 6.0;
        final half = (22 - i * 4) * waterT;
        canvas.drawLine(
          Offset(c.dx - half, yy),
          Offset(c.dx + half, yy),
          Paint()
            ..strokeWidth = 1.0
            ..strokeCap = StrokeCap.round
            ..color = _inkSoft.withValues(alpha: (0.42 - i * 0.1) * reveal),
        );
      }
    }
    canvas.restore();

    // 飞墨点
    final dots = [
      (c.dx + 46, c.dy - 40, 2.6),
      (c.dx + 55, c.dy - 31, 1.4),
      (c.dx - 52, c.dy + 40, 1.8),
      (c.dx - 44, c.dy + 48, 1.1),
    ];
    for (final d in dots) {
      canvas.drawCircle(
        Offset(d.$1, d.$2),
        d.$3,
        Paint()..color = _ink.withValues(alpha: 0.30 * reveal),
      );
    }

    // 右下朱砂小印：「荆」
    final sealT = ((t - 0.65) / 0.25).clamp(0.0, 1.0);
    if (sealT > 0) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - 45, size.height - 47, 22, 24),
        const Radius.circular(3),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = _sealRed.withValues(alpha: 0.90 * sealT),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '荆',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 14,
            height: 1.0,
            color: const Color(0xFFFFF7EC).withValues(alpha: sealT),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          size.width - 45 + (22 - tp.width) / 2,
          size.height - 47 + (24 - tp.height) / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _InkWashEmblemPainter old) =>
      old.t != t || old.spin != spin;
}

/// ── 墨金背景：深墨底 + 巨型罗盘环 + 落金滴 + 柔光尘粒 ──
class _InkGoldBackdropPainter extends CustomPainter {
  const _InkGoldBackdropPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final grow = Curves.easeOutCubic.transform((progress / 0.45).clamp(0.0, 1.0));
    final drift = Curves.easeInOutCubic.transform(progress.clamp(0.0, 1.0));

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0D0805), Color(0xFF130D07), Color(0xFF080503)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(Offset.zero & size),
    );

    final focus = Offset(w * 0.5, h * 0.34);
    final glowR = math.max(w, h) * 0.62;
    canvas.drawCircle(
      focus,
      glowR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFE4C47F).withValues(alpha: 0.20 * grow),
            const Color(0xFFB06A4A).withValues(alpha: 0.10 * grow),
            const Color(0x00000000),
          ],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(Rect.fromCircle(center: focus, radius: glowR)),
    );

    // 罗盘同心环
    final R = math.min(w * 0.44, h * 0.24);
    final ringCenter = Offset(w * 0.5, h * 0.33);
    final rot = -0.5 + drift * 0.85;
    canvas.save();
    canvas.translate(ringCenter.dx, ringCenter.dy);
    canvas.rotate(rot);
    final ringPaint = Paint()..style = PaintingStyle.stroke..strokeWidth = 0.8;
    for (final k in [1.0, 0.86, 0.60, 0.34]) {
      ringPaint.color = const Color(0xFFC8A96A)
          .withValues(alpha: (k == 1.0 ? 0.18 : 0.09) * grow);
      canvas.drawCircle(Offset.zero, R * k, ringPaint);
    }
    for (var i = 0; i < 64; i++) {
      final a = i * math.pi * 2 / 64;
      final major = i % 8 == 0;
      final len = major ? 9.0 : 4.0;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        dir * (R - len),
        dir * R,
        Paint()
          ..strokeWidth = major ? 1.1 : 0.65
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFE4C47F)
              .withValues(alpha: (major ? 0.36 : 0.14) * grow),
      );
    }
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi * 2 / 12;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawCircle(
        dir * (R * 0.47),
        1.4,
        Paint()
          ..color = const Color(0xFFE4C47F).withValues(alpha: 0.32 * grow),
      );
    }
    canvas.restore();

    // 金色落滴 + 扩散涟漪
    final dropT = (progress / 0.24).clamp(0.0, 1.0);
    if (dropT < 1) {
      final dy = -30 + (focus.dy + 30) * Curves.easeInCubic.transform(dropT);
      canvas.drawCircle(
        Offset(focus.dx, dy),
        5,
        Paint()
          ..color = const Color(0xFFF2E2BA).withValues(alpha: 0.85)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2),
      );
      canvas.drawCircle(
        Offset(focus.dx, dy),
        13,
        Paint()
          ..color = const Color(0xFFE4C47F).withValues(alpha: 0.25)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 8),
      );
    } else {
      final rt = ((progress - 0.24) / 0.6).clamp(0.0, 1.0);
      for (var i = 0; i < 3; i++) {
        final p = (rt - i * 0.16).clamp(0.0, 1.0);
        if (p <= 0) continue;
        canvas.drawCircle(
          focus,
          12 + p * (R * 0.75),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFFE4C47F).withValues(alpha: 0.22 * (1 - p)),
        );
      }
    }

    // 悬停金屑
    final dust = Paint();
    for (var i = 0; i < 42; i++) {
      final seed = i * 7.919;
      final px = w * (0.06 + 0.88 * ((math.sin(seed * 1.37) + 1) / 2));
      final py = h * (0.08 + 0.78 * ((math.cos(seed * 2.11) + 1) / 2));
      final wave = 0.5 + 0.5 * math.sin(seed * 3.1 + progress * 7.8);
      final edge = (1 - (px / w - 0.5).abs() * 1.1).clamp(0.2, 1.0);
      dust.color = const Color(0xFFF7EDD9).withValues(
        alpha: (0.035 + 0.20 * wave * grow * edge),
      );
      canvas.drawCircle(Offset(px, py), 0.6 + (i % 3) * 0.55, dust);
    }

    // 四周暗角
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          radius: 0.96,
          colors: [
            Colors.transparent,
            const Color(0xFF080503).withValues(alpha: 0.46),
            const Color(0xFF060402).withValues(alpha: 0.92),
          ],
          stops: const [0.5, 0.84, 1.0],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _InkGoldBackdropPainter old) =>
      old.progress != progress;
}

/// ── 水墨背景：纸白淡灰 + 层叠远山 + 流雾 + 细墨点 ──
class _InkWashBackdropPainter extends CustomPainter {
  const _InkWashBackdropPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final grow = Curves.easeOutCubic.transform((progress / 0.5).clamp(0.0, 1.0));
    final drift = Curves.easeInOutCubic.transform(progress.clamp(0.0, 1.0));

    // 纸白底
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF5F6F6), Color(0xFFEEF0F0), Color(0xFFE2E6E7)],
          stops: [0.0, 0.6, 1.0],
        ).createShader(Offset.zero & size),
    );

    // 淡墨光晕
    final focus = Offset(w * 0.5, h * 0.34);
    canvas.drawCircle(
      focus,
      math.max(w, h) * 0.55,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF8A9299).withValues(alpha: 0.11 * grow),
            const Color(0x00000000),
          ],
        ).createShader(Rect.fromCircle(center: focus, radius: math.max(w, h) * 0.55)),
    );

    // 流动的宣纸纹理横线
    final grain = Paint()
      ..strokeWidth = 0.6
      ..color = const Color(0xFF6B737A).withValues(alpha: 0.035);
    for (var i = 0; i < 32; i++) {
      final y = h * (i + 0.5) / 32;
      canvas.drawLine(Offset(0, y), Offset(w, y), grain);
    }

    // 三层水墨远山（从底部缓缓升起）
    final rise = 0.35 + 0.65 * grow;
    final layers = [
      (0.80, 0.20, const Color(0xFF9AA1A7), 0.16),
      (0.86, 0.16, const Color(0xFF6D757C), 0.13),
      (0.92, 0.12, const Color(0xFF394047), 0.10),
    ];
    for (var li = 0; li < layers.length; li++) {
      final (baseFrac, ampFrac, color, alpha) = layers[li];
      final baseY = h * baseFrac + (1 - rise) * h * 0.12;
      final amp = h * ampFrac * rise;
      final p = Path()..moveTo(0, baseY);
      const steps = 6;
      for (var i = 1; i <= steps; i++) {
        final x = w * i / steps;
        final peak = i.isEven ? 0.0 : 1.0;
        final y = baseY - amp * peak * (0.6 + 0.25 * (li % 2));
        final prevX = w * (i - 1) / steps;
        final cpx = (prevX + x) / 2;
        final cpy = baseY - amp * peak * 1.45;
        p.quadraticBezierTo(cpx, cpy, x, y);
      }
      p
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(p, Paint()..color = color.withValues(alpha: alpha));
    }

    // 流雾带
    for (var i = 0; i < 3; i++) {
      final y = h * (0.74 + i * 0.06);
      final cx = w * (((0.2 + i * 0.3) + drift * 0.08 * (i.isEven ? 1 : -1)) % 1.0);
      final rx = w * 0.48;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, y), width: rx, height: h * 0.045),
        Paint()
          ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.42 * grow)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 12),
      );
    }

    // 飘散墨点
    final dot = Paint();
    for (var i = 0; i < 22; i++) {
      final seed = i * 9.31;
      final px = w * (0.08 + 0.84 * ((math.sin(seed * 1.73) + 1) / 2));
      final py = h * (0.10 + 0.55 * ((math.cos(seed * 2.37) + 1) / 2)) -
          drift * 10 * (0.5 + 0.5 * math.sin(seed));
      dot.color = const Color(0xFF4D555C).withValues(
        alpha: 0.05 + 0.10 * (((i % 4) / 4) * grow),
      );
      canvas.drawCircle(Offset(px, py), 0.7 + (i % 3) * 0.5, dot);
    }

    // 边缘轻雾（浅色不留黑角）
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          radius: 0.98,
          colors: [
            Colors.transparent,
            const Color(0xFFE7E9E7).withValues(alpha: 0.2),
            const Color(0xFFE2E5E3).withValues(alpha: 0.5),
          ],
          stops: const [0.58, 0.86, 1.0],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _InkWashBackdropPainter old) =>
      old.progress != progress;
}

/// 标题下的细金线 + 中央菱形。
class _OrnamentLinePainter extends CustomPainter {
  const _OrnamentLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final cx = size.width / 2;
    final gap = 9.0;
    final line = Paint()
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          Color(0x00C8A96A),
          MjColors.goldLine,
        ],
      ).createShader(Rect.fromLTWH(0, cy, size.width * 0.5 - gap, 1));
    // 左线
    canvas.drawLine(Offset(0, cy), Offset(cx - gap, cy), line);
    // 右线
    final right = Paint()
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          MjColors.goldLine,
          Color(0x00C8A96A),
        ],
      ).createShader(Rect.fromLTWH(cx + gap, cy, size.width * 0.5 - gap, 1));
    canvas.drawLine(Offset(cx + gap, cy), Offset(size.width, cy), right);
    // 中央菱形
    final d = Path()
      ..moveTo(cx, cy - 4.2)
      ..lineTo(cx + 4.2, cy)
      ..lineTo(cx, cy + 4.2)
      ..lineTo(cx - 4.2, cy)
      ..close();
    canvas.drawPath(
      d,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = MjColors.goldBright.withValues(alpha: 0.88),
    );
    canvas.drawCircle(Offset(cx, cy), 1.3, Paint()..color = MjColors.liquidPearl);
  }

  @override
  bool shouldRepaint(covariant _OrnamentLinePainter oldDelegate) => false;
}

/// 底部进度：细金线 + 流动高光 + 端点星。
class _ProgressFiligreePainter extends CustomPainter {
  const _ProgressFiligreePainter({required this.value});

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final w = size.width;
    final v = value.clamp(0.0, 1.0);
    final track = Paint()
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = MjColors.goldLine.withValues(alpha: 0.16);
    canvas.drawLine(Offset(0, cy), Offset(w, cy), track);

    if (v <= 0) return;
    final end = w * v;
    final glow = Paint()
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          const Color(0x00C8A96A),
          MjColors.goldBright.withValues(alpha: 0.20),
          MjColors.liquidPearl.withValues(alpha: 0.26),
        ],
      ).createShader(Rect.fromLTWH(0, cy - 3, end, 6))
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6);
    canvas.drawLine(Offset(0, cy), Offset(end, cy), glow);

    final line = Paint()
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          MjColors.goldLine.withAlpha(0x22),
          MjColors.goldBright,
          MjColors.liquidPearl,
        ],
        stops: [0.0, 0.62, 1.0],
      ).createShader(Rect.fromLTWH(0, cy - 1, end, 2));
    canvas.drawLine(Offset(0, cy), Offset(end, cy), line);

    // 进度端点柔光星
    canvas.drawCircle(
      Offset(end, cy),
      4.5,
      Paint()
        ..color = MjColors.goldBright.withValues(alpha: 0.28)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4),
    );
    canvas.drawCircle(Offset(end, cy), 1.6, Paint()..color = MjColors.liquidPearl);
  }

  @override
  bool shouldRepaint(covariant _ProgressFiligreePainter oldDelegate) =>
      oldDelegate.value != value;
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5.5,
      height: 5.5,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: (active ? MjColors.goldBright : MjColors.jade)
            .withValues(alpha: 0.92),
        boxShadow: [
          BoxShadow(
            color: (active ? MjColors.goldBright : MjColors.jade)
                .withValues(alpha: 0.55),
            blurRadius: 7,
            spreadRadius: 1,
          ),
        ],
      ),
    );
  }
}
