/// 子页面外壳：悬浮液态玻璃页头 + 全屏沉浸光场。
///
/// 页头不再是一条不透明横栏，而是一枚悬浮玻璃胶囊：
/// 下方滚动内容从玻璃后面穿过，返回键、标题、操作按钮全部收进同一块玻璃。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import 'liquid_glass.dart';
import 'surface.dart';

class MjPageShell extends StatelessWidget {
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

  /// child 是否已自带滚动。为 false 时外壳只加顶部留白，不包滚动。
  final bool scroll;

  /// 底部固定区（如主按钮、播放条）
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    // 页头高度随系统字号放大；给内容起始位置留出等比余量，
    // 避免大字号机型上页头盖住第一行内容。
    final ts = MediaQuery.textScalerOf(context).scale(14) / 14;
    final scalePad = ts.isFinite ? ts.clamp(1.0, 1.3).toDouble() : 1.0;
    final reserve = (subtitle == null ? 82.0 : 94.0) * (1 + (scalePad - 1) * 0.55);
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final body = scroll
        ? SingleChildScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              MjGrid.s4,
              MjGrid.s2,
              MjGrid.s4,
              MjGrid.s12 + 76 + bottomInset,
            ),
            child: child,
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              MjGrid.s4,
              MjGrid.s2,
              MjGrid.s4,
              0,
            ),
            child: child,
          );

    // 二级页面（push 出来的路由）统一铺全页毛玻璃；主界面五栏位于首个路由，
    // 保持原有沉浸光场，不额外压一层全页玻璃底色。
    final isSecondary = ModalRoute.of(context)?.isFirst != true;

    return Scaffold(
      backgroundColor: MjColors.inkBase,
      extendBody: true,
      body: MjAmbientBackdrop(
        glass: isSecondary,
        child: Stack(
          children: [
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.only(top: reserve),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: body),
                      if (bottom != null)
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              MjGrid.s4,
                              MjGrid.s2,
                              MjGrid.s4,
                              MjGrid.s3,
                            ),
                            child: bottom!,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              top: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _Header(
                    title: title,
                    subtitle: subtitle,
                    actions: actions,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, this.subtitle, this.actions = const []});

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return MjGlassPanel(
      radius: 27,
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      child: Row(
        children: [
          MjPressable(
            scale: 0.92,
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).maybePop();
            },
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: MjColors.isLight
                      ? const [Color(0xCCFFFFFF), Color(0x99F0F1F2)]
                      : const [Color(0x2EFFF3DD), Color(0x0FFFF3DD)],
                ),
                border: Border.all(
                  color: MjColors.isLight
                      ? const Color(0x33687078)
                      : const Color(0x47FFF3DD),
                  width: 1,
                ),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 16,
                color: MjColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: MjColors.isLight
                    ? const Color(0x4D687078)
                    : const Color(0x73F5E7C8),
                width: 1,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: MjColors.isLight
                    ? const [
                        Color(0xFFFFFFFF),
                        Color(0xFFF4F5F6),
                        Color(0xFFE9EAEB),
                      ]
                    : const [
                        Color(0x40E4C47F),
                        Color(0x14F5E7C8),
                        Color(0x0AFFFFFF),
                      ],
              ),
              boxShadow: [
                BoxShadow(
                  color: MjColors.isLight
                      ? const Color(0x1A000000)
                      : const Color(0x22E4C47F),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              title.isEmpty ? '墨' : title.characters.first,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 17,
                height: 1,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MOJING · LIQUID ARCHIVE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 8.2,
                    letterSpacing: 1.5,
                    color: MjColors.goldLine,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 20.5,
                    height: 1.22,
                    letterSpacing: 1.2,
                    color: MjColors.textPrimary,
                    shadows: [
                      Shadow(
                        color: MjColors.isLight
                            ? const Color(0x14000000)
                            : const Color(0x66000000),
                        blurRadius: 8,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10.5,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// 顶部提示条（离线、未登录、积分不足…）：玻璃胶囊底 + 语义色柔光。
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

    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s4),
      child: MjGlassPanel(
        radius: 18,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        tint: color,
        tinted: true,
        child: Row(
          children: [
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.6),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  height: 1.6,
                  color: color,
                ),
              ),
            ),
            if (action != null && actionLabel != null)
              TextButton(
                onPressed: action,
                child: Text(
                  actionLabel!,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.caption,
                    color: color,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum MjNoticeTone { info, warn, error }