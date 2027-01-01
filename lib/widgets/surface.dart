/// 墨荆核心共享组件：沉浸光场 / 纸面卡片 / 胶囊按钮 / 节标题 / 提醒条。
///
/// 全部色彩统一引用 `MjColors`，严格零硬编码色值与零实时 BackdropFilter。
library;

import '../ui_kit.dart';
import '../state/haptics.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import '../state/perf.dart';
import 'ink_paper.dart';
import 'liquid_glass.dart';

/// 页面底层沉浸光场（全应用统一入口）。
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

/// 内容卡片：温润宣纸 / 深墨浮纸面 + 1px 发丝线边框，零模糊开销。
class MjPaperCard extends StatelessWidget {
  const MjPaperCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s5),
    this.onTap,
    this.radius = MjRadius.outer,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) => MjInkPaper(
        padding: padding,
        onTap: onTap,
        radius: radius,
        child: child,
      );
}

/// 重点卡片：同心外圆角 24 + 柔和阴影 + 可选色韵提示，零 BackdropFilter。
class MjGlassCard extends StatelessWidget {
  const MjGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s5),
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
  Widget build(BuildContext context) {
    return MjGlassPanel(
      padding: padding,
      onTap: onTap,
      radius: radius,
      tint: tint,
      tinted: tint != null,
      blur: false,
      child: child,
    );
  }
}

/// 简约大气的胶囊按钮：主按钮（鎏金/徽墨实心）与次按钮（素纸细边）。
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
  final bool filled;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return _MjLiquidButton(
      label: label,
      onPressed: onPressed,
      filled: filled,
      icon: icon,
      expand: expand,
    );
  }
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

  @override
  Widget build(BuildContext context) {
    final perf = MjPerfScope.of(context);
    final enabled = widget.onPressed != null;
    final primary = widget.filled;
    final light = MjColors.isLight;

    final Color fg;
    if (!enabled) {
      fg = primary
          ? MjColors.textOnGold.withValues(alpha: 0.45)
          : MjColors.textMuted.withValues(alpha: 0.6);
    } else {
      fg = primary ? MjColors.textOnGold : MjColors.goldBright;
    }

    final BoxDecoration deco;
    if (primary) {
      deco = BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.pill),
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  MjColors.btnPrimaryTop,
                  MjColors.btnPrimaryMid,
                  MjColors.btnPrimaryBottom,
                ],
                stops: const [0.0, 0.5, 1.0],
              )
            : null,
        color: enabled ? null : MjColors.goldLine.withValues(alpha: 0.35),
        boxShadow: enabled && perf.shadowsEnabled && !kNoEffectsBuild
            ? [
                BoxShadow(
                  color: light
                      ? MjColors.cardShadow
                      : MjColors.goldLine.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                  spreadRadius: -5,
                ),
              ]
            : null,
      );
    } else {
      deco = BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.pill),
        color: enabled
            ? MjColors.btnSecondaryFace
            : MjColors.surfaceSubtle.withValues(alpha: 0.6),
        border: Border.all(
          color: enabled ? MjColors.hairlineStrong : MjColors.hairline,
          width: 1,
        ),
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
        letterSpacing: 0.4,
        color: fg,
      ),
    );

    final row = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 17, color: fg),
          const SizedBox(width: MjGrid.s2),
        ],
        if (widget.expand)
          Expanded(child: textWidget)
        else
          Flexible(child: textWidget),
      ],
    );

    Widget btn = DecoratedBox(
      decoration: deco,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          splashColor: (primary ? MjColors.textOnGold : MjColors.goldBright)
              .withValues(alpha: 0.12),
          highlightColor: Colors.transparent,
          onHighlightChanged: (h) {
            if (_pressed != h) setState(() => _pressed = h);
          },
          onTap: enabled
              ? () {
                  MjHaptics.light();
                  widget.onPressed?.call();
                }
              : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s6,
                vertical: 12,
              ),
              child: row,
            ),
          ),
        ),
      ),
    );

    if (perf.pressScaleEnabled && perf.animationsEnabled) {
      btn = AnimatedScale(
        scale: _pressed ? MjMotion.pressScale : 1.0,
        duration: MjMotion.micro,
        curve: MjMotion.softOut,
        child: btn,
      );
    }

    if (widget.expand) {
      return SizedBox(width: double.infinity, child: btn);
    }
    return btn;
  }
}

/// 复制 / 轻操作胶囊。
class MjCopyCapsule extends StatelessWidget {
  const MjCopyCapsule({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MjPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: MjColors.surfaceSubtle,
          border: Border.all(color: MjColors.hairline, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.copy_rounded, size: 13, color: MjColors.goldBright),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption - 1,
                fontWeight: FontWeight.w500,
                color: MjColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 1px 东方发丝分隔线。
class MjHairLine extends StatelessWidget {
  const MjHairLine({super.key, this.vertical = false, this.opacity = 0.18});

  final bool vertical;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final c = MjColors.goldLine.withValues(alpha: opacity);
    if (vertical) {
      return SizedBox(
        width: 1,
        child: DecoratedBox(decoration: BoxDecoration(color: c)),
      );
    }
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: DecoratedBox(decoration: BoxDecoration(color: c)),
    );
  }
}

/// 简约大气的章节标题行（序号 + 衬线主标题 + 细金线留白 + 可选右侧操作）。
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
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.pill),
              color: MjColors.goldBright.withValues(
                alpha: MjColors.isLight ? 0.08 : 0.14,
              ),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.20),
                width: 0.8,
              ),
            ),
            child: Text(
              index,
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: MjColors.goldBright,
                fontFeatures: MjFont.tabularNums,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 20,
                height: MjFont.lineSection,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w500,
                color: MjColors.textPrimary,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: MjGrid.s2),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// 统一必要提醒横幅：不打扰但清晰醒目（积分消耗、免责参考、登录引导、风险警示）。
class MjReminderBanner extends StatelessWidget {
  const MjReminderBanner({
    super.key,
    required this.text,
    this.title,
    this.icon = Icons.info_outline_rounded,
    this.tone,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? title;
  final IconData icon;
  final Color? tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final accent = tone ?? MjColors.amber;
    return MjInkPaper(
      radius: MjRadius.inner,
      tint: accent,
      highlight: false,
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s4,
        vertical: MjGrid.s3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.caption,
                      fontWeight: FontWeight.w600,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  text,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.caption,
                    height: 1.55,
                    color: MjColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: MjGrid.s2),
            MjInkCapsule(
              label: actionLabel!,
              active: true,
              onTap: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
