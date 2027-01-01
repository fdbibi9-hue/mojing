/// 底部五栏导航（悬浮胶囊）。
///
/// - 固定 5 个，顺序不可变：主页 → 术数 → 知识库 → 综合 → 我的
/// - 半透明纸面 + 细高光描边，无实时 BackdropFilter
/// - 点击 / 按住左右拖动都跟手；松手按最近栏位立即切页，不回弹
/// - 胶囊指示器只跟随当前栏位做轻量过渡，不依赖 PageController
/// - 只在主界面出现；不被内容、音乐播放器或其它浮层挡住
library;

import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/l10n.dart';
import 'page_shell.dart' show resolveEffectiveGlassFx;

/// 五个主入口（顺序锁死，不要调整）。
enum MjTab {
  home('主页', Icons.home_outlined, Icons.home_rounded),
  shushu('术数', Icons.grid_view_outlined, Icons.grid_view_rounded),
  knowledge('知识库', Icons.menu_book_outlined, Icons.menu_book_rounded),
  comprehensive('综合', Icons.insights_outlined, Icons.insights_rounded),
  me('我的', Icons.person_outline_rounded, Icons.person_rounded);

  const MjTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class MjBottomNav extends StatefulWidget {
  const MjBottomNav({
    super.key,
    required this.current,
    required this.onSelected,
  });

  final int current;
  final ValueChanged<int> onSelected;

  @override
  State<MjBottomNav> createState() => _MjBottomNavState();
}

class _MjBottomNavState extends State<MjBottomNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _settle;
  bool _dragging = false;
  bool _settling = false;
  double _dragProgress = 0;
  double _settleFrom = 0;
  double _settleTo = 0;
  double _velocity = 0;
  double _stretch = 0;
  double _lastX = 0;
  int _lastStep = 0;
  Duration _lastTime = Duration.zero;

  @override
  void initState() {
    super.initState();
    _dragProgress = widget.current.toDouble();
    _lastStep = widget.current;
    _settle = AnimationController(vsync: this, duration: MjMotion.page)
      ..addListener(() {
        if (mounted && _settling) setState(() {});
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && _settling) {
          setState(() => _settling = false);
        }
      });
  }

  @override
  void didUpdateWidget(covariant MjBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.current != widget.current && !_dragging) {
      _animateTo(widget.current.toDouble());
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    final from = _visualProgress();
    if ((from - target).abs() < 0.01) {
      _dragProgress = target;
      return;
    }
    setState(() {
      _settling = true;
      _settleFrom = from;
      _settleTo = target;
      _stretch = 0;
    });
    _settle.forward(from: 0);
  }

  double _visualProgress() {
    if (_dragging) return _dragProgress;
    if (_settling) {
      final t = Curves.easeOutCubic.transform(_settle.value);
      return _settleFrom + (_settleTo - _settleFrom) * t;
    }
    return widget.current.toDouble();
  }

  void _onStart(DragStartDetails d, double itemW) {
    _settle.stop();
    _lastX = d.localPosition.dx;
    _lastTime = Duration.zero;
    _velocity = 0;
    _stretch = 0;
    _dragProgress = ((_lastX - itemW / 2) / itemW).clamp(0.0, 4.0);
    _lastStep = _dragProgress.round();
    setState(() {
      _dragging = true;
      _settling = false;
    });
  }

  void _onUpdate(DragUpdateDetails d, double itemW) {
    if (!_dragging) return;
    final x = d.localPosition.dx;
    final dx = x - _lastX;
    final dt = d.sourceTimeStamp ?? Duration.zero;
    final deltaUs = _lastTime == Duration.zero
        ? 16000.0
        : math.max(4000.0, (dt - _lastTime).inMicroseconds.toDouble());
    final instV = dx / (deltaUs / 1000000.0);
    _velocity = _velocity * 0.55 + instV * 0.45;
    _lastX = x;
    _lastTime = dt;
    final next = ((x - itemW / 2) / itemW).clamp(0.0, 4.0);
    final step = next.round();
    if (step != _lastStep) {
      _lastStep = step;
      HapticFeedback.selectionClick();
    }
    setState(() {
      _dragProgress = next;
      _stretch = (_velocity.abs() / 1800.0).clamp(0.0, 1.0);
    });
  }

  void _onEnd(DragEndDetails d) {
    if (!_dragging) return;
    final target = _dragProgress.round().clamp(0, 4);
    final from = _dragProgress;
    setState(() {
      _dragging = false;
      _settling = true;
      _settleFrom = from;
      _settleTo = target.toDouble();
      _stretch = 0;
    });
    _settle.forward(from: 0);
    HapticFeedback.lightImpact();
    if (target != widget.current) {
      widget.onSelected(target);
    } else if ((from - target).abs() > 0.02) {
      widget.onSelected(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final bottomPad = math.max(10.0, bottomInset + 4.0);
    final light = MjColors.isLight;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomPad),
      child: Builder(
        builder: (context) {
          final fx = resolveEffectiveGlassFx(context);
          final gColors = MjGlassFxThemeColors.of(MjColors.style);
          final fxOff = fx.blurSigma <= 0.5 && fx.highlight <= 0.01;
          final blur = fxOff ? 0.0 : (fx.blurSigma * 0.85).clamp(0.0, fx.blurSigma);
          final shadowAlpha = fxOff
              ? 0.0
              : (fx.floatShadow * (light ? 0.22 : 0.42)).clamp(0.0, 0.42);
          final borderAlpha = fxOff
              ? 0.18
              : (0.16 + fx.highlight * 0.34).clamp(0.10, 0.55);

          final inner = AnimatedContainer(
            duration: MjMotion.panel,
            curve: MjMotion.appleEase,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(34),
              color: gColors.surfaceBase.withValues(
                alpha: fxOff ? fx.bgOpacity : (fx.bgOpacity + 0.08).clamp(0.42, 0.96),
              ),
              border: Border.all(
                color: gColors.edgeHighlight.withValues(alpha: borderAlpha),
                width: 0.9,
              ),
            ),
            child: Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            height: 58,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final itemW = constraints.maxWidth / MjTab.values.length;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (d) => _onStart(d, itemW),
                  onHorizontalDragUpdate: (d) => _onUpdate(d, itemW),
                  onHorizontalDragEnd: _onEnd,
                  child: Builder(
                    builder: (context) {
                      final progress = _visualProgress().clamp(0.0, 4.0);
                      final stretch = _dragging ? _stretch : 0.0;
                      final pillW = itemW - 4 + 7 * stretch;
                      final pillL = progress * itemW + 2 - 3.5 * stretch;
                      final pillT = 2 + 1.2 * stretch;
                      final pillB = 2 + 1.2 * stretch;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: pillL,
                            top: pillT,
                            bottom: pillB,
                            width: pillW,
                            child: const _ActivePill(),
                          ),
                          Row(
                            children: [
                              for (var i = 0; i < MjTab.values.length; i++)
                                Expanded(
                                  child: _NavItem(
                                    tab: MjTab.values[i],
                                    activeT: (1.0 - (progress - i).abs())
                                        .clamp(0.0, 1.0),
                                    selected:
                                        widget.current == i && !_dragging,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      widget.onSelected(i);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
          );

          return RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                boxShadow: (kNoEffectsBuild || shadowAlpha <= 0.005)
                    ? null
                    : [
                        BoxShadow(
                          color: gColors.shadow.withValues(alpha: shadowAlpha),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                          spreadRadius: -6,
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(34),
                child: (!kNoEffectsBuild && blur > 0.5)
                    ? BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                        child: inner,
                      )
                    : inner,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ActivePill extends StatelessWidget {
  const _ActivePill();

  @override
  Widget build(BuildContext context) {
    final light = MjColors.isLight;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(29),
        color: light
            ? MjColors.goldBright.withValues(alpha: 0.10)
            : MjColors.goldBright.withValues(alpha: 0.16),
        border: Border.all(
          color: MjColors.goldBright.withValues(alpha: light ? 0.28 : 0.42),
          width: 0.8,
        ),
        boxShadow: kNoEffectsBuild
            ? null
            : [
                BoxShadow(
                  color: light
                      ? Colors.black.withValues(alpha: 0.08)
                      : MjColors.goldBright.withValues(alpha: 0.18),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.activeT,
    required this.selected,
    required this.onTap,
  });

  final MjTab tab;
  final double activeT;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(
      MjColors.textMuted,
      MjColors.goldBright,
      activeT,
    )!;
    final labelColor = Color.lerp(
      MjColors.textMuted,
      MjColors.textPrimary,
      activeT,
    )!;
    return Semantics(
      button: true,
      selected: selected,
      label: L10n.auto(tab.label),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              activeT > 0.5 ? tab.activeIcon : tab.icon,
              size: 21 + 1.5 * activeT,
              color: color,
            ),
            const SizedBox(height: 2.5),
            Text(
              L10n.auto(tab.label),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.2,
                height: 1.1,
                letterSpacing: 0.2,
                color: labelColor,
                fontWeight:
                    activeT > 0.5 ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
