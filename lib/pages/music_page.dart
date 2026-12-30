/// 音乐：服务器流式播放。
///
/// 音频不打进包（14M），全部走 `/api/music/*`：
/// 搜索 → 换址（服务端签短 token）→ 流（支持 Range，可拖进度）。
///
/// 两个必须遵守的点：
/// 1. `/api/music/*` 有**同源门禁**，请求要带 Referer/Origin，`MjHttp` 已统一补；
/// 2. 播放地址是带 token 的临时地址，过期会 401——重新换址即可，不要缓存。
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../music/player_controller.dart';

import '../design/tokens.dart';
import '../core/api_config.dart';
import '../remote/music_api.dart';
import '../state/remote_config.dart';
import '../widgets/remote_announcements.dart';
import '../state/app_state.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

class MusicPage extends StatefulWidget {
  const MusicPage({super.key});

  @override
  State<MusicPage> createState() => _MusicPageState();
}

class _MusicPageState extends State<MusicPage> {
  final MusicApi _api = const MusicApi();
  final MusicPlayerController _player = MusicPlayerController.instance;
  final TextEditingController _kw = TextEditingController();

  List<MusicSong> _results = const [];
  MusicSong? _current;
  bool _searching = false;
  bool _loading = false;
  String? _error;

  MusicSong? get _nowPlaying => _player.current ?? _current;

  void _seekStart(double v) {
    _player.previewPosition(Duration(milliseconds: v.round()));
  }

  void _seekChanged(double v) {
    _player.previewPosition(Duration(milliseconds: v.round()));
  }

  void _seekEnd(double v) {
    _player.endDrag();
    _player.seek(Duration(milliseconds: v.round()));
  }

  // 兼容旧模板的镜像状态：从全局控制器读取（本页不再自持 AudioPlayer）
  Duration get _pos => _player.position;
  Duration get _dur => _player.duration;
  bool get _playing => _player.playing;

  void _onPlayerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _player.addListener(_onPlayerChanged);
    RemoteConfigService.instance.addListener(_onPlayerChanged);
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayerChanged);
    RemoteConfigService.instance.removeListener(_onPlayerChanged);
    _kw.dispose();
    super.dispose();
  }

  String _apiMessage(MjApiException e, String fallback) {
    try {
      final decoded = jsonDecode(e.body);
      if (decoded is Map) {
        final msg = decoded['message'] ?? decoded['error'];
        if (msg != null && '$msg'.trim().isNotEmpty) return '$msg';
      }
    } catch (_) {}
    return fallback;
  }

  Future<void> _syncBalance(num? balance) async {
    final state = AppScope.maybeRead(context);
    if (state == null) return;
    if (balance != null) {
      await state.applyPointsBalance(balance.toDouble());
    }
    unawaited(state.refreshUser());
  }

  Future<void> _search() async {
    final q = _kw.text.trim();
    if (q.isEmpty) return;
    final state = AppScope.maybeRead(context);
    if (state == null || !state.isLoggedIn) {
      setState(() {
        _error = "请先登录后再搜索音乐（每次搜索消耗 ${RemoteConfigService.instance.config.musicSearchPoints} 积分）";
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final result = await _api.searchWithMeta(q);
      if (!mounted) return;
      await _syncBalance(result.balance);
      if (!mounted) return;
      setState(() {
        _results = result.songs;
        _searching = false;
      });
    } on MjApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 402) {
        try {
          final decoded = jsonDecode(e.body);
          if (decoded is Map && decoded['balance'] is num) {
            await _syncBalance((decoded['balance'] as num).toDouble());
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _error = switch (e.statusCode) {
          401 => "请先登录后再搜索音乐（每次搜索消耗 ${RemoteConfigService.instance.config.musicSearchPoints} 积分）",
          402 => "积分不足，搜索音乐需消耗 ${RemoteConfigService.instance.config.musicSearchPoints} 积分",
          502 => '搜索暂时不可用，请稍后重试',
          _ => _apiMessage(e, '搜索失败，请稍后重试'),
        };
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '搜索失败，请稍后重试';
        _searching = false;
      });
    }
  }

  Future<void> _play(MusicSong song) async {
    setState(() {
      _loading = true;
      _error = null;
      _current = song;
    });
    try {
      await _player.play(song);
      setState(() => _loading = false);
      _player.setQueue(_results);
    } on MjApiException catch (e) {
      setState(() {
        _error = e.statusCode == 401
            ? '播放地址已过期，请重新点一次'
            : '获取播放地址失败（${e.statusCode}）';
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = '播放失败：$e';
        _loading = false;
      });
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return MjPageShell(
      title: '音乐',
      subtitle: '在线试听 · 不占包体',
      bottom: _nowPlaying == null ? null : _playerBar(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) MjNotice(text: _error!, tone: MjNoticeTone.warn),

          const MjRemoteAnnouncements(placement: 'music'),
          _defaultTrackCard(),
          const SizedBox(height: MjGrid.s4),

          ListenableBuilder(
            listenable: RemoteConfigService.instance,
            builder: (context, _) {
              final cfg = RemoteConfigService.instance.config;
              return MjReminderBanner(
                title: cfg.musicReminderTitle,
                text: cfg.musicReminderText,
                icon: Icons.music_note_rounded,
              );
            },
          ),
          const SizedBox(height: MjGrid.s4),

          // 搜索
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _kw,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.body,
                    color: MjColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '搜歌名 / 歌手',
                    hintStyle: TextStyle(color: MjColors.textMuted),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x33)),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: MjColors.goldLine),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              MjPillButton(
                label: _searching ? '搜索中' : '搜索',
                onPressed: _searching ? null : _search,
              ),
            ],
          ),

          const SizedBox(height: MjGrid.s6),

          if (_searching)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s10),
              child: MjLoading(message: '搜索中'),
            )
          else if (_results.isEmpty)
            const MjEmptyView(
              message: '搜一首听听',
              hint: '登录后可搜索并在线试听，音乐不随安装包分发',
            )
          else
            for (final s in _results)
              Padding(
                padding: const EdgeInsets.only(bottom: MjGrid.s2),
                child: MjPaperCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MjGrid.s4,
                    vertical: MjGrid.s3,
                  ),
                  onTap: () => _play(s),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: MjFont.serif,
                                fontSize: 15,
                                color: _current?.id == s.id
                                    ? MjColors.goldBright
                                    : MjColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.artistText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: MjFont.tiny,
                                color: MjColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_current?.id == s.id && _loading)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: MjColors.goldLine,
                          ),
                        )
                      else
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 20,
                          color: MjColors.goldLine,
                        ),
                    ],
                  ),
                ),
              ),

          const SizedBox(height: MjGrid.s6),
          const MjDisclaimer(
            '音频在线试听（320k mp3），不在安装包内。'
            '播放地址为短时签名地址，过期需重新获取。',
          ),
          const SizedBox(height: MjGrid.s8),
        ],
      ),
    );
  }

  Widget _defaultTrackCard() {
    final playingDefault = _player.isDefaultTrack && _player.playing;
    final pausedDefault = _player.isDefaultTrack && !_player.playing;
    final status = _player.loading && (_player.current == null || _player.isDefaultTrack)
        ? '正在准备默认背景曲'
        : playingDefault
            ? '正在播放'
            : pausedDefault
                ? (_player.userPaused ? '已按你的选择暂停' : '已暂停')
                : _player.current == null
                    ? '开屏后自动播放，不消耗搜索积分'
                    : '当前在播其他曲目，默认曲可随时切回';
    return MjPaperCard(
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '默认背景曲',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              letterSpacing: 1.6,
              color: MjColors.goldBright.withValues(alpha: 0.78),
            ),
          ),
          const SizedBox(height: MjGrid.s1),
          Text(
            RemoteConfigService.instance.config.defaultTrackName,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 22,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            status,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              MjPillButton(
                label: playingDefault ? '暂停' : '播放默认曲',
                onPressed: () async {
                  if (_player.isDefaultTrack) {
                    await _player.toggle();
                  } else {
                    await _player.playDefaultTrack();
                  }
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _playerBar() {
    final song = _nowPlaying!;
    final maxValue = _dur.inMilliseconds <= 0
        ? 1.0
        : _dur.inMilliseconds.toDouble();
    final value =
        _pos.inMilliseconds.toDouble().clamp(0.0, maxValue);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${song.name} · ${song.artistText}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: MjFont.caption,
                  color: MjColors.textPrimary,
                ),
              ),
            ),
            IconButton(
              onPressed: () async {
                await _player.toggle();
              },
              icon: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: MjColors.goldBright,
              ),
            ),
          ],
        ),
        Row(
          children: [
            Text(
              _fmt(_pos),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10,
                color: MjColors.textMuted,
                fontFeatures: MjFont.tabularNums,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 5),
                  activeTrackColor: MjColors.goldBright,
                  inactiveTrackColor: MjColors.goldLine.withValues(alpha: 0.2),
                  thumbColor: MjColors.goldBright,
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                // 2026-12-17 修复拖动不跟手：拖动中只更新本地显示位置，
                // 松手才真正 seek；避免每个拖动事件都触发网络 seek 又被旧进度回调覆盖。
                child: Slider(
                  value: value,
                  max: maxValue,
                  onChangeStart: _seekStart,
                  onChanged: _seekChanged,
                  onChangeEnd: _seekEnd,
                ),
              ),
            ),
            Text(
              _fmt(_dur),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10,
                color: MjColors.textMuted,
                fontFeatures: MjFont.tabularNums,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
