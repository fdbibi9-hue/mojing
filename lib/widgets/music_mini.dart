/// 音乐悬浮小卡片（网页端 MusicPlayer 收起/展开态的 Flutter 对齐）。
///
/// - 收起：44px 圆形徽标，右下角悬浮、可拖动；播放中 ♫ / 暂停 ♪。
/// - 展开：底部弹出播放面板（当前曲目 + 进度条 + 上一首/播放/下一首 + 关闭）。
///   播放由全局控制器承担，展开收起、切页都不中断。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../music/player_controller.dart';
import '../state/remote_config.dart';
import 'liquid_glass.dart';

/// 悬浮徽标。挂在主 Stack 顶层（MojingApp 内、底部导航之上）。
class MusicBadge extends StatefulWidget {
  const MusicBadge({super.key, this.onOpenMusicPage});

  /// 打开「搜索歌曲」页的回调，由应用入口注入（widget 层不直接依赖 pages 层）。
  /// 不传时点击搜索入口只关闭面板，便于测试单独挂载。
  final VoidCallback? onOpenMusicPage;

  @override
  State<MusicBadge> createState() => _MusicBadgeState();
}

class _MusicBadgeState extends State<MusicBadge> {
  final MusicPlayerController _c = MusicPlayerController.instance;
  Offset _pos = const Offset(16, 186); // 相对右下的偏移，悬在底栏之上

  void _openPanel() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: _MusicPanel(onOpenMusicPage: widget.onOpenMusicPage),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (ctx, _) {
        final media = MediaQuery.of(context);
        final left =
            (media.size.width - 44 - _pos.dx).clamp(8.0, media.size.width - 52);
        final top =
            (media.size.height - _pos.dy).clamp(60.0, media.size.height - 80);
        return Positioned(
          left: left,
          top: top,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanUpdate: (d) {
              setState(() {
                // _pos 存的是距右下角的距离：手指向右/下移动时，
                // 右/下边距应同步减小，卡片才会跟手同向移动。
                // 之前纵向误写成了 +，导致上下拖动方向相反。
                _pos = Offset(
                  (_pos.dx - d.delta.dx).clamp(0.0, media.size.width - 60),
                  (_pos.dy - d.delta.dy).clamp(146.0, media.size.height - 80),
                );
              });
            },
            child: _badge(),
          ),
        );
      },
    );
  }

  Widget _badge() {
    return MjGlassPanel(
      radius: 22,
      padding: EdgeInsets.zero,
      tinted: true,
      tint: MjColors.goldBright,
      onTap: _openPanel,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: _c.loading
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    valueColor: AlwaysStoppedAnimation(MjColors.goldBright),
                  ),
                )
              : Text(
                  _c.playing ? '♫' : '♪',
                  style: TextStyle(
                    fontSize: 17,
                    color: MjColors.goldBright,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }
}

// ── 展开面板 ────────────────────────────────────────────────

class _MusicPanel extends StatelessWidget {
  const _MusicPanel({this.onOpenMusicPage});

  final VoidCallback? onOpenMusicPage;

  @override
  Widget build(BuildContext context) {
    final c = MusicPlayerController.instance;
    return SafeArea(
      child: AnimatedBuilder(
        animation: c,
        builder: (ctx, _) => _body(ctx),
      ),
    );
  }

  Widget _body(BuildContext ctx) {
    final c = MusicPlayerController.instance;
    final song = c.current;
    final pct = c.duration <= Duration.zero
        ? 0.0
        : (c.position.inMilliseconds / c.duration.inMilliseconds).clamp(0.0, 1.0);
    String fmt(Duration d) =>
        '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

    final title = song == null
        ? '音乐播放器'
        : '${song.name} · ${song.artists.join('/')}';
    final note = song == null
        ? (c.error ?? RemoteConfigService.instance.config.defaultTrackNote)
        : (c.error ??
            (c.isDefaultTrack
                ? '默认背景曲 · 切页不打断 · 切到后台自动暂停'
                : '在线试听 · 网易云源'));

    final bar = GestureDetector(
      onHorizontalDragUpdate: (d) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box == null) return;
        final w = box.size.width - MjGrid.s5 * 2;
        if (w <= 0) return;
        c.seekTo((d.localPosition.dx / w).clamp(0.0, 1.0));
      },
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 3,
              backgroundColor: MjColors.goldLine.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(MjColors.goldLine),
            ),
          ),
          const SizedBox(height: MjGrid.s1),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(fmt(c.position),
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      fontFeatures: MjFont.tabularNums,
                      color: MjColors.textMuted)),
              Text(fmt(c.duration),
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      fontFeatures: MjFont.tabularNums,
                      color: MjColors.textMuted)),
            ],
          ),
        ],
      ),
    );

    final controls = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed:
              song == null ? null : () => c.playPrev(),
          icon: Icon(Icons.skip_previous,
              size: 28, color: MjColors.textSecondary),
        ),
        const SizedBox(width: MjGrid.s4),
        GestureDetector(
          onTap: song == null ? null : () => c.toggle(),
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: MjColors.goldBright.withValues(alpha: 0.14),
              border:
                  Border.all(color: MjColors.goldLine.withValues(alpha: 0.5)),
            ),
            child: Icon(
              c.playing ? Icons.pause : Icons.play_arrow,
              size: 26,
              color: MjColors.goldBright,
            ),
          ),
        ),
        const SizedBox(width: MjGrid.s4),
        IconButton(
          onPressed: song == null ? null : () => c.playNext(),
          icon: Icon(Icons.skip_next, size: 28, color: MjColors.textSecondary),
        ),
      ],
    );

    final head = Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 17,
                color: MjColors.textPrimary),
          ),
        ),
        GestureDetector(
          onTap: () => Navigator.of(ctx).pop(),
          child: Icon(Icons.close, size: 18, color: MjColors.textMuted),
        ),
      ],
    );

    final footer = Center(
      child: Text(
        '仅为沉浸研习提供背景音 · 请自行支持正版音乐',
        style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 10,
            color: MjColors.textMuted),
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(MjGrid.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          head,
          const SizedBox(height: MjGrid.s2),
          Text(note,
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted)),
          const SizedBox(height: MjGrid.s4),
          bar,
          const SizedBox(height: MjGrid.s4),
          controls,
          const SizedBox(height: MjGrid.s3),
          Center(
            child: GestureDetector(
              onTap: () {
                // 先关闭面板；页面跳转交给应用入口注入的回调，避免 widgets 反向依赖 pages。
                Navigator.of(ctx).pop();
                onOpenMusicPage?.call();
              },
              child: Text(
                '搜索歌曲 →',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.goldBright,
                ),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          footer,
        ],
      ),
    );
  }
}
