/// 子页面外壳与顶部盘式悬浮导航（v2.6.3 液态玻璃 · 沉浸光感 · 7 档特效）。
///
/// 设计要点：
/// - 顶部采用盘式悬浮容器，不贴死屏幕边缘，四周留安全间距；
/// - 滚动三态平滑过渡：初始态轻透明弱模糊 → 滚动增强不透明度/模糊/柔和阴影 → 深滚强化玻璃与细分割/渐变遮罩；
/// - 7 档特效强度（0/20/35/50/65/80/100%）与双主题（ink / light）独立参数，档位/主题切换平滑无闪烁；
/// - 性能优先：RepaintBoundary 隔离、滚动仅更新 ValueNotifier、0% 档不挂载 BackdropFilter、模糊半径受 maxBlurSigma 上限约束；
/// - 保留原有返回键、衬线标题、副标题与操作入口层级。
library;

import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import '../ui_kit.dart';
import '../state/haptics.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/app_state.dart';
import '../state/remote_config.dart';
import '../state/l10n.dart';
import 'ink_paper.dart';
import 'liquid_glass.dart';
import 'surface.dart';

/// 从当前上下文解析生效的 7 档液态玻璃参数（监听 AppState 与 RemoteConfig）。
MjGlassFxLevelParams resolveEffectiveGlassFx(BuildContext context) {
  if (kNoEffectsBuild) {
    return MjGlassFxConfig.defaults.resolveParams(
      style: MjColors.style,
      level: 0,
    );
  }
  final state = AppScope.maybeOf(context);
  if (state != null) {
    return state.effectiveGlassFxParams;
  }
  final cfg = RemoteConfigService.instance.config.glassFx;
  return cfg.resolveParams(
    style: MjColors.style,
    level: cfg.defaultLevel,
  );
}

class MjPageShell extends StatefulWidget {
  const MjPageShell({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.scroll = true,
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final bool scroll;
  final Widget? bottom;

  @override
  State<MjPageShell> createState() => _MjPageShellState();
}

class _MjPageShellState extends State<MjPageShell> {
  final ValueNotifier<double> _scrollProgress = ValueNotifier<double>(0.0);

  @override
  void dispose() {
    _scrollProgress.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (!widget.scroll) return false;
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final pixels = notification.metrics.pixels;
    final next = (pixels / 160.0).clamp(0.0, 1.0);
    if ((next - _scrollProgress.value).abs() >= 0.008 ||
        (next == 0.0 && _scrollProgress.value != 0.0) ||
        (next == 1.0 && _scrollProgress.value != 1.0)) {
      _scrollProgress.value = next;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final ts = MediaQuery.textScalerOf(context).scale(14) / 14;
    final scalePad = ts.isFinite ? ts.clamp(1.0, 1.3).toDouble() : 1.0;
    final reserve =
        (widget.subtitle == null ? 84.0 : 96.0) * (1 + (scalePad - 1) * 0.55);
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    final body = widget.scroll
        ? SingleChildScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              MjGrid.s4,
              reserve + MjGrid.s4,
              MjGrid.s4,
              MjGrid.s12 + 76 + bottomInset,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: widget.child,
              ),
            ),
          )
        : Padding(
            padding: EdgeInsets.fromLTRB(
              MjGrid.s4,
              reserve + MjGrid.s4,
              MjGrid.s4,
              0,
            ),
            child: widget.child,
          );

    final isSecondary = ModalRoute.of(context)?.isFirst != true;

    return Scaffold(
      backgroundColor: MjColors.inkBase,
      extendBody: true,
      body: MjAmbientBackdrop(
        glass: isSecondary,
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Positioned.fill(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: body),
                      if (widget.bottom != null)
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              MjGrid.s4,
                              MjGrid.s2,
                              MjGrid.s4,
                              MjGrid.s3,
                            ),
                            child: widget.bottom!,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: MjFloatingDiscNav(
                  title: L10n.auto(widget.title),
                  subtitle: widget.subtitle == null
                      ? null
                      : L10n.auto(widget.subtitle!),
                  actions: widget.actions,
                  showBackButton: true,
                  scrollProgress: widget.scroll ? _scrollProgress : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 顶部盘式悬浮导航（供 MjPageShell 与 HomePage 共用）。
class MjFloatingDiscNav extends StatelessWidget {
  const MjFloatingDiscNav({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.showBackButton = true,
    this.scrollProgress,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool showBackButton;
  final ValueListenable<double>? scrollProgress;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RemoteConfigService.instance,
      builder: (context, _) {
        final targetParams = resolveEffectiveGlassFx(context);
        final themeColors = MjGlassFxThemeColors.of(MjColors.style);

        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: targetParams.blurSigma),
          duration: MjMotion.panel,
          curve: MjMotion.appleEase,
          builder: (context, animBlur, _) {
            final t = targetParams.blurSigma <= 0.01
                ? (animBlur <= 0.05 ? 0.0 : 1.0)
                : (animBlur / targetParams.blurSigma).clamp(0.0, 1.0);
            final activeParams = targetParams.blurSigma <= 0.01 && animBlur <= 0.05
                ? targetParams
                : MjGlassFxLevelParams(
                    bgOpacity: targetParams.bgOpacity,
                    blurSigma: animBlur,
                    highlight: targetParams.highlight * t,
                    innerShadow: targetParams.innerShadow * t,
                    floatShadow: targetParams.floatShadow * t,
                    ambient: targetParams.ambient * t,
                    scrollRange: targetParams.scrollRange,
                  );

            if (scrollProgress == null) {
              return _DiscNavBody(
                title: title,
                subtitle: subtitle,
                actions: actions,
                showBackButton: showBackButton,
                scrollProgress: 0.0,
                params: activeParams,
                colors: themeColors,
              );
            }
            return ValueListenableBuilder<double>(
              valueListenable: scrollProgress!,
              builder: (context, progress, _) => _DiscNavBody(
                title: title,
                subtitle: subtitle,
                actions: actions,
                showBackButton: showBackButton,
                scrollProgress: progress,
                params: activeParams,
                colors: themeColors,
              ),
            );
          },
        );
      },
    );
  }
}

class _DiscNavBody extends StatelessWidget {
  const _DiscNavBody({
    required this.title,
    this.subtitle,
    required this.actions,
    required this.showBackButton,
    required this.scrollProgress,
    required this.params,
    required this.colors,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool showBackButton;
  final double scrollProgress;
  final MjGlassFxLevelParams params;
  final MjGlassFxThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final p = scrollProgress.clamp(0.0, 1.0);
    final sr = params.scrollRange;
    final fxOff = params.blurSigma <= 0.5 && params.highlight <= 0.01;

    // 滚动三态插值：顶部初始态轻透明 → 滚动中增强不透明度/模糊/阴影 → 深滚清晰分割
    final effOpacity = fxOff
        ? params.bgOpacity
        : (params.bgOpacity - 0.10 * sr * (1 - p) + 0.18 * sr * p)
            .clamp(0.32, 0.96);
    final effBlur = fxOff
        ? 0.0
        : (params.blurSigma * (0.58 + 0.42 * p)).clamp(0.0, params.blurSigma);
    final radius = MjRadius.outer - (fxOff ? 0.0 : 2.0 * p * sr);
    final vPad = 8.0 - (fxOff ? 0.0 : 1.5 * p * sr);
    final borderAlpha = fxOff
        ? 0.16
        : (0.12 + params.highlight * (0.16 + 0.12 * p)).clamp(0.08, 0.28);
    final shadowAlpha = fxOff
        ? 0.0
        : (params.floatShadow * (0.16 + 0.26 * p)).clamp(0.0, 0.45);
    final dividerAlpha = (0.06 + 0.16 * p).clamp(0.04, 0.24);
    final scrimAlpha = fxOff ? (0.08 * p) : (0.10 + 0.28 * p).clamp(0.0, 0.42);

    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        showBackButton ? 8 : 16,
        vPad,
        12,
        vPad,
      ),
      child: Row(
        children: [
          if (showBackButton) ...[
            MjPressable(
              onTap: () {
                MjHaptics.selection();
                Navigator.of(context).maybePop();
              },
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MjColors.surfaceSubtle,
                  border: Border.all(color: MjColors.hairline, width: 1),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 16,
                  color: MjColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 19,
                    height: MjFont.lineTitle,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w500,
                    color: MjColors.textPrimary,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      height: 1.5,
                      letterSpacing: 0.3,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: 6),
            ...actions,
          ],
        ],
      ),
    );

    final innerSurface = AnimatedContainer(
      duration: MjMotion.micro,
      curve: MjMotion.appleEase,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.surfaceBase.withValues(alpha: effOpacity),
            colors.surfaceBase.withValues(
              alpha: (effOpacity + (fxOff ? 0.0 : 0.06)).clamp(0.0, 0.98),
            ),
          ],
        ),
        border: Border.all(
          color: colors.edgeHighlight.withValues(alpha: borderAlpha),
          width: 0.9,
        ),
      ),
      child: Stack(
        children: [
          // 顶部液态边缘高光与轻微折射层（0% 档关闭）
          if (!fxOff && params.highlight > 0.01)
            Positioned(
              top: 0,
              left: 14,
              right: 14,
              height: 1.2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colors.edgeHighlight.withValues(alpha: 0),
                      colors.edgeHighlight.withValues(
                        alpha: (params.highlight * 0.28).clamp(0.0, 0.22),
                      ),
                      colors.brandShimmer.withValues(
                        alpha: (params.innerShadow * 0.18).clamp(0.0, 0.20),
                      ),
                      colors.edgeHighlight.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          // 底部柔和细分割线（随滚动显现，中性低透明）
          if (p > 0.04)
            Positioned(
              bottom: 0,
              left: 16,
              right: 16,
              height: 0.7,
              child: ColoredBox(
                color: colors.divider.withValues(alpha: dividerAlpha),
              ),
            ),
          content,
        ],
      ),
    );

    final disc = Container(
      key: const ValueKey('mj-floating-disc-nav'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: (kNoEffectsBuild || shadowAlpha <= 0.005)
            ? null
            : [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: shadowAlpha),
                  blurRadius: 14 + 10 * p * sr,
                  offset: Offset(0, 5 + 4 * p * sr),
                  spreadRadius: -5,
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: (!kNoEffectsBuild && effBlur > 0.5)
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: effBlur, sigmaY: effBlur),
                child: innerSurface,
              )
            : innerSurface,
      ),
    );

    return RepaintBoundary(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 顶部渐变遮罩，让内容从导航下方穿过时边界清晰不混淆
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: subtitle == null ? 86 : 98,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      colors.scrimBase.withValues(alpha: scrimAlpha),
                      colors.scrimBase.withValues(alpha: scrimAlpha * 0.35),
                      colors.scrimBase.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 顶部沉浸环境光（随滚动轻微偏移，低亮度不影响文字对比度，严格零蓝色）
          if (!fxOff && params.ambient > 0.01)
            Positioned(
              top: -12,
              left: 0,
              right: 0,
              height: 92,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -1.0 + p * 0.18),
                      radius: 1.15,
                      colors: [
                        colors.ambientGlow.withValues(
                          alpha: (params.ambient * 0.22).clamp(0.0, 0.16),
                        ),
                        colors.brandShimmer.withValues(
                          alpha: (params.ambient * 0.12).clamp(0.0, 0.10),
                        ),
                        colors.ambientGlow.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: disc,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 提示横幅：重要提醒、积分提示、离线回退与错误反馈。
class MjNotice extends StatelessWidget {
  const MjNotice({
    super.key,
    required this.text,
    this.action,
    this.actionLabel,
    this.tone = MjNoticeTone.info,
  });

  final String text;
  final VoidCallback? action;
  final String? actionLabel;
  final MjNoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      MjNoticeTone.info => MjColors.goldLine,
      MjNoticeTone.warn => MjColors.amber,
      MjNoticeTone.error => MjColors.error,
    };
    final icon = switch (tone) {
      MjNoticeTone.info => Icons.info_outline_rounded,
      MjNoticeTone.warn => Icons.warning_amber_rounded,
      MjNoticeTone.error => Icons.error_outline_rounded,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s4),
      child: MjInkPaper(
        radius: MjRadius.inner,
        tint: color,
        highlight: false,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  height: 1.55,
                  color: MjColors.textPrimary,
                ),
              ),
            ),
            if (action != null && actionLabel != null) ...[
              const SizedBox(width: 8),
              MjInkCapsule(
                label: actionLabel!,
                active: true,
                tone: color,
                onTap: action,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum MjNoticeTone { info, warn, error }
