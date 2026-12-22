/// 底部五栏液态玻璃导航（Apple Liquid Glass 悬浮胶囊）。
///
/// - 固定 5 个，顺序不可变：主页 → 术数 → 知识库 → 综合 → 我的
/// - 悬浮在页面与沉浸光场之上，背景实时模糊、折射、带焦散高光
/// - 点击 / 按住左右拖动都跟手；拖动时水滴沿移动方向轻微拉长并压扁，
///   松手按最近栏位立即切页，不回弹
/// - 只在主界面出现；不被内容、音乐播放器或其它浮层挡住
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/perf.dart';
import 'liquid_glass.dart';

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
    required this.controller,
    required this.onSelected,
  });

  final int current;
  final PageController controller;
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
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  double _controllerProgress() {
    final c = widget.controller;
    if (c.hasClients && c.position.haveDimensions) {
      final p = c.page;
      if (p != null) return p;
    }
    return widget.current.toDouble();
  }

  double _visualProgress() {
    if (_dragging) return _dragProgress;
    if (_settling) {
      final t = Curves.easeOutCubic.transform(_settle.value);
      return _settleFrom + (_settleTo - _settleFrom) * t;
    }
    return _controllerProgress();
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
    } else {
      // 已回到当前页，但拖动偏移需要收回当前栏位
      if ((from - target).abs() > 0.02) {
        widget.onSelected(target);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final perf = MjPerfScope.of(context);
    final bottomPad = math.max(10.0, bottomInset + 4.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomPad),
      child: MjGlassPanel(
        radius: 34,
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
                child: AnimatedBuilder(
                  animation: widget.controller,
                  builder: (context, _) {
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
                          child: _ActivePill(
                            strength: perf.glassFxEnabled
                                ? (0.55 + 0.45 * perf.effectiveStrength)
                                : 0.35,
                            live: perf.animationsEnabled,
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < MjTab.values.length; i++)
                              Expanded(
                                child: _NavItem(
                                  tab: MjTab.values[i],
                                  activeT:
                                      (1.0 - (progress - i).abs()).clamp(0.0, 1.0),
                                  selected: widget.current == i && !_dragging,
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
  }
}

class _ActivePill extends StatelessWidget {
  const _ActivePill({required this.strength, required this.live});

  final double strength;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: ShapeBorderClipper(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(29),
        ),
        textDirection: TextDirection.ltr,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: MjColors.isLight
                ? const [
                    Color(0xFFFFFFFF),
                    Color(0xFFF8F9F9),
                    Color(0xFFEEF1F2),
                  ]
                : const [
                    Color(0x38FFF5E0),
                    Color(0x1FE4C47F),
                    Color(0x0CFFFFFF),
                  ],
            stops: const [0.0, 0.45, 1.0],
          ),
          boxShadow: kNoEffectsBuild
              ? null
              : [
                  BoxShadow(
                    color: MjColors.isLight
                        ? const Color(0x1A000000)
                        : const Color(0x33E4C47F),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color: MjColors.isLight
                        ? const Color(0x10000000)
                        : const Color(0x22000000),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: CustomPaint(
          painter: MjGlassSpecularPainter(
            radius: 29,
            strength: 0.82 * strength,
            dispersion: 0.55,
            tint: MjColors.goldBright,
            live: live,
            repaint: MjLiquidClock.frame,
          ),
          child: const SizedBox.expand(),
        ),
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
      label: tab.label,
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
              tab.label,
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