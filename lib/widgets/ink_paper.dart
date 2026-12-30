/// 轻量纸感卡片、胶囊标签、印章与评分条（v2.5.0 东方留白体系）。
///
/// 零 BackdropFilter，滚动列表与内容块全部使用此组件保持轻快帧率。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';

class MjInkPaper extends StatelessWidget {
  const MjInkPaper({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(MjGrid.s5),
    this.onTap,
    this.radius = MjRadius.outer,
    this.highlight = true,
    this.tint,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final bool highlight;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final light = MjColors.isLight;
    final br = BorderRadius.circular(radius);
    final bg = tint == null
        ? MjColors.inkCard
        : Color.alphaBlend(
            tint!.withValues(alpha: light ? 0.06 : 0.09),
            MjColors.inkCard,
          );
    final border = tint == null
        ? MjColors.hairline
        : tint!.withValues(alpha: light ? 0.34 : 0.38);

    final card = RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: br,
          border: Border.all(color: border, width: 1),
          boxShadow: light && !kNoEffectsBuild
              ? [
                  BoxShadow(
                    color: MjColors.cardShadow,
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                    spreadRadius: -4,
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: br,
          child: Stack(
            children: [
              if (highlight && !kNoEffectsBuild)
                Positioned(
                  left: 18,
                  right: 18,
                  top: 0,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            MjColors.glassHighlight.withValues(alpha: 0),
                            MjColors.glassHighlight.withValues(
                              alpha: light ? 0.85 : 0.28,
                            ),
                            MjColors.glassHighlight.withValues(alpha: 0),
                          ],
                        ),
                      ),
                      child: const SizedBox(height: 1, width: double.infinity),
                    ),
                  ),
                ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return card;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: br,
        splashColor: MjColors.goldBright.withValues(alpha: 0.08),
        highlightColor: MjColors.goldBright.withValues(alpha: 0.04),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap?.call();
        },
        child: card,
      ),
    );
  }
}

/// 胶囊标签 / 快捷切换入口。
class MjInkCapsule extends StatelessWidget {
  const MjInkCapsule({
    super.key,
    required this.label,
    this.onTap,
    this.active = false,
    this.tone,
  });

  final String label;
  final VoidCallback? onTap;
  final bool active;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final light = MjColors.isLight;
    final Color fg;
    if (tone != null) {
      fg = tone!;
    } else if (!active) {
      fg = MjColors.textSecondary;
    } else {
      fg = light ? MjColors.textOnGold : MjColors.goldBright;
    }
    final Color bg;
    if (!active) {
      bg = MjColors.surfaceSubtle;
    } else if (light) {
      bg = tone ?? MjColors.goldBright;
    } else {
      bg = (tone ?? MjColors.goldBright).withValues(alpha: 0.16);
    }
    final borderColor = active
        ? (tone ?? MjColors.goldBright)
        : MjColors.hairline;

    final child = AnimatedContainer(
      duration: MjMotion.micro,
      curve: MjMotion.softOut,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.pill),
        color: bg,
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 12.5,
          height: 1.15,
          fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          color: fg,
        ),
      ),
    );
    if (onTap == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap?.call();
      },
      child: child,
    );
  }
}

/// 吉凶印章：朱砂 / 鎏金 / 玉翠，印泥框体随双主题自动适配。
class MjFortuneSeal extends StatelessWidget {
  const MjFortuneSeal({super.key, required this.fortune, this.compact = false});

  final String fortune;
  final bool compact;

  Color get _tone => switch (fortune) {
    '大吉' => MjColors.isLight ? MjColors.cinnabar : MjColors.goldBright,
    '中吉' => MjColors.jade,
    '平' => MjColors.amber,
    '小凶' => MjColors.liquidCopper,
    _ => MjColors.error,
  };

  @override
  Widget build(BuildContext context) {
    final size = compact ? 52.0 : 66.0;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        border: Border.all(color: _tone.withValues(alpha: 0.78), width: 1.4),
        color: _tone.withValues(alpha: MjColors.isLight ? 0.08 : 0.11),
      ),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.inner - 3),
          border: Border.all(color: _tone.withValues(alpha: 0.30), width: 0.8),
        ),
        child: Text(
          fortune,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: compact ? 14 : 16,
            height: 1.15,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w500,
            color: _tone,
          ),
        ),
      ),
    );
  }
}

/// 0–100 评分条。
class MjScoreBar extends StatelessWidget {
  const MjScoreBar({super.key, required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final t = (score.clamp(0, 100)) / 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '今日评分',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
            const Spacer(),
            Text(
              '$score / 100',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: MjColors.goldBright,
                fontFeatures: MjFont.tabularNums,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                ColoredBox(
                  color: MjColors.goldLine.withValues(alpha: 0.22),
                  child: const SizedBox.expand(),
                ),
                FractionallySizedBox(
                  widthFactor: t,
                  child: ColoredBox(
                    color: MjColors.goldBright,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
