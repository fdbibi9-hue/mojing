/// 全局音乐播放器（网页端 MusicPlayer 的 Flutter 对齐）。
///
/// 与网页一致的行为：
/// - 全局常驻：收起/展开/切页都**不中断播放**（控制器是单例，页面只订阅）。
/// - 播放地址由 `/api/music/url` 换取，音频经 `/api/music/stream` 服务器代理；
///   URL 带短签名会过期，取址失败给明确文案而不是静默。
/// - 收起态是一个可拖动的圆形小卡片（44px），播放中显示 ♫、暂停显示 ♪。
///
/// 用法：`MusicPlayerController.instance` 全局持有；悬浮小卡片由
/// `MusicBadge` 挂在主 Stack 顶层；音乐页与卡片共用同一实例。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../remote/api_client.dart';
import '../remote/music_api.dart';

class MusicPlayerController extends ChangeNotifier {
  MusicPlayerController._();

  static final MusicPlayerController instance = MusicPlayerController._();

  final MusicApi _api = const MusicApi();
  AudioPlayer? _player;

  MusicSong? _current;
  List<MusicSong> _queue = const [];
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _loading = false;
  String? _error;

  MusicSong? get current => _current;
  List<MusicSong> get queue => _queue;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get playing => _playing;
  bool get loading => _loading;
  String? get error => _error;

  void setQueue(List<MusicSong> songs) => _queue = songs;

  AudioPlayer _ensurePlayer() {
    if (_player == null) {
      final player = AudioPlayer();
      _player = player;
      // 2026-12-17 修复：进度/时长/状态流只订阅一次。
      // 旧实现每次 play() 都重新 listen，多次点歌后会叠加多个订阅，
      // 位置回调互相覆盖，拖动进度条时会被旧位置拽回去。
      player.positionStream.listen((p) {
        // 用户正在拖动时不被播放器回调覆盖（见 seekTo 的乐观更新）
        if (_dragging) return;
        _position = p;
        notifyListeners();
      });
      player.durationStream.listen((d) {
        _duration = d ?? Duration.zero;
        notifyListeners();
      });
      player.playerStateStream.listen((st) {
        if (st.playing != _playing) {
          _playing = st.playing;
          notifyListeners();
        }
      });
    }
    return _player!;
  }

  bool _dragging = false;

  Future<void> play(MusicSong song) async {
    final player = _ensurePlayer();
    _current = song;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final link = await _api.playUrl(song.id);
      await player.setUrl(link.url);
      _position = Duration.zero;
      _duration = player.duration ?? Duration.zero;
      await player.play();
      _playing = true;
      _loading = false;
      notifyListeners();
    } on MjApiException catch (e) {
      _loading = false;
      _error = e.statusCode == 401
          ? '播放地址已过期，请重新点一次'
          : '获取播放地址失败（${e.statusCode}）';
      notifyListeners();
    } catch (e) {
      _loading = false;
      _error = '播放失败，换一首试试';
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    final player = _ensurePlayer();
    if (_playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  /// 拖动进度条：percent 为 0..1。乐观更新位置，手指跟得上。
  Future<void> seekTo(double percent) async {
    if (_duration <= Duration.zero) return;
    final target = _duration * percent.clamp(0.0, 1.0);
    await seek(target);
  }

  /// 跳到指定位置；先更新本地位置再让播放器 seek。
  Future<void> seek(Duration target) async {
    if (_duration <= Duration.zero) return;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    _dragging = true;
    _position = clamped;
    notifyListeners();
    try {
      final player = _ensurePlayer();
      await player.seek(clamped);
    } finally {
      _dragging = false;
    }
  }

  /// 拖动中：只更新显示位置，不发 seek。
  void previewPosition(Duration target) {
    if (_duration <= Duration.zero) return;
    _dragging = true;
    _position = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    notifyListeners();
  }

  /// 松手：结束拖动状态。
  void endDrag() {
    _dragging = false;
  }

  Future<void> playNext() async {
    if (_queue.isEmpty || _current == null) return;
    final idx = _queue.indexWhere((s) => s.id == _current!.id);
    final next = _queue[(idx + 1) % _queue.length];
    await play(next);
  }

  Future<void> playPrev() async {
    if (_queue.isEmpty || _current == null) return;
    final idx = _queue.indexWhere((s) => s.id == _current!.id);
    final prev = _queue[(idx - 1 + _queue.length) % _queue.length];
    await play(prev);
  }
}
