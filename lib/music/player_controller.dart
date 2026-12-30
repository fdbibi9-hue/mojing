/// 全局音乐播放器（网页端 MusicPlayer 的 Flutter 对齐）。
///
/// 与网页一致的行为：
/// - 全局常驻：收起/展开/切页都**不中断播放**（控制器是单例，页面只订阅）。
/// - 开屏自动播放默认背景曲《空山•野马》，不走搜索扣费。
/// - 用户手动暂停后，切页或回到前台都尊重该选择，不强行重播。
/// - 应用进入后台（paused / hidden / detached）立刻暂停，不在后台偷跑。
/// - 播放地址由 `/api/music/url` 或 `/api/music/default` 取得；
///   URL 带短签名会过期，取址失败给明确文案而不是静默。
///
/// 用法：`MusicPlayerController.instance` 全局持有；悬浮小卡片由
/// `MusicBadge` 挂在主 Stack 顶层；音乐页与卡片共用同一实例。
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';

import '../core/api_config.dart';
import '../remote/music_api.dart';

/// 可替换的音频后端，便于单元测试不依赖真机播放器。
abstract class MusicAudioBackend {
  Future<void> setUrl(String url);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setLooping(bool looping);
  Duration get position;
  Duration get duration;
  bool get playing;
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;
}

class JustAudioBackend implements MusicAudioBackend {
  JustAudioBackend([AudioPlayer? player]) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  @override
  Future<void> setUrl(String url) => _player.setUrl(url);

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setLooping(bool looping) =>
      _player.setLoopMode(looping ? LoopMode.one : LoopMode.off);

  @override
  Duration get position => _player.position;

  @override
  Duration get duration => _player.duration ?? Duration.zero;

  @override
  bool get playing => _player.playing;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream =>
      _player.playerStateStream.map((st) => st.playing);
}

typedef MusicDefaultFetcher = Future<MusicDefaultTrack> Function();
typedef MusicUrlFetcher = Future<MusicPlayUrl> Function(int id, {String level});

class MusicPlayerController extends ChangeNotifier {
  MusicPlayerController._({
    MusicApi? api,
    MusicAudioBackend? audio,
    MusicDefaultFetcher? fetchDefault,
    MusicUrlFetcher? fetchPlayUrl,
  })  : _api = api ?? const MusicApi(),
        _injectedAudio = audio,
        _fetchDefault = fetchDefault,
        _fetchPlayUrl = fetchPlayUrl;

  static final MusicPlayerController instance = MusicPlayerController._();

  /// 测试用独立实例：可注入取址与音频后端，不碰全局单例的真机播放器。
  @visibleForTesting
  factory MusicPlayerController.forTest({
    MusicApi? api,
    MusicAudioBackend? audio,
    MusicDefaultFetcher? fetchDefault,
    MusicUrlFetcher? fetchPlayUrl,
  }) =>
      MusicPlayerController._(
        api: api,
        audio: audio,
        fetchDefault: fetchDefault,
        fetchPlayUrl: fetchPlayUrl,
      );

  final MusicApi _api;
  final MusicAudioBackend? _injectedAudio;
  final MusicDefaultFetcher? _fetchDefault;
  final MusicUrlFetcher? _fetchPlayUrl;

  MusicAudioBackend? _audio;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<bool>? _playSub;

  MusicSong? _current;
  List<MusicSong> _queue = const [];
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _loading = false;
  String? _error;
  bool _dragging = false;

  /// 用户是否亲手点过暂停。为 true 时切页、回前台都不强行重播。
  bool _userPaused = false;

  /// 因切到后台而暂停；回前台且用户未手动暂停时再续播。
  bool _pausedByLifecycle = false;

  bool _defaultAutoPlayStarted = false;
  bool _loopingDefault = false;
  String? _defaultUrl;

  MusicSong? get current => _current;
  List<MusicSong> get queue => _queue;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get playing => _playing;
  bool get loading => _loading;
  String? get error => _error;
  bool get userPaused => _userPaused;
  bool get pausedByLifecycle => _pausedByLifecycle;
  bool get loopingDefault => _loopingDefault;

  bool get isDefaultTrack {
    final name = _current?.name ?? '';
    return name.contains('空山') && name.contains('野马');
  }

  void setQueue(List<MusicSong> songs) => _queue = songs;

  MusicAudioBackend _ensureAudio() {
    if (_audio != null) return _audio!;
    final audio = _injectedAudio ?? JustAudioBackend();
    _audio = audio;
    _posSub = audio.positionStream.listen((p) {
      if (_dragging) return;
      _position = p;
      notifyListeners();
    });
    _durSub = audio.durationStream.listen((d) {
      _duration = d ?? Duration.zero;
      notifyListeners();
    });
    _playSub = audio.playingStream.listen((playing) {
      if (playing != _playing) {
        _playing = playing;
        notifyListeners();
      }
    });
    return audio;
  }

  Future<MusicPlayUrl> _resolvePlayUrl(int id) {
    final custom = _fetchPlayUrl;
    if (custom != null) return custom(id);
    return _api.playUrl(id);
  }

  Future<MusicDefaultTrack> _resolveDefaultTrack() {
    final custom = _fetchDefault;
    if (custom != null) return custom();
    return _api.fetchDefaultTrack();
  }

  Future<void> play(MusicSong song) async {
    _userPaused = false;
    _pausedByLifecycle = false;
    _loopingDefault = false;
    await _playResolved(song, loop: false);
  }

  Future<void> _playResolved(
    MusicSong song, {
    required bool loop,
    String? url,
  }) async {
    final audio = _ensureAudio();
    _current = song;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final playUrl = url ?? (await _resolvePlayUrl(song.id)).url;
      await audio.setLooping(loop);
      await audio.setUrl(playUrl);
      _position = Duration.zero;
      _duration = audio.duration;
      await audio.play();
      _playing = true;
      _loading = false;
      _loopingDefault = loop;
      if (loop) _defaultUrl = playUrl;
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

  /// 用户主动点「播放默认曲」：切回《空山•野马》，不受启动只播一次的限制。
  Future<void> playDefaultTrack() async {
    _userPaused = false;
    _pausedByLifecycle = false;
    await _startDefaultTrack(force: true);
  }

  /// 启动后拉取并播放《空山•野马》。已在播、用户已暂停、或已经尝试过则不再强行重来。
  Future<void> ensureDefaultTrackAutoPlay() => _startDefaultTrack(force: false);

  Future<void> _startDefaultTrack({required bool force}) async {
    if (!force && _userPaused) return;
    if (!force && _playing && _current != null) return;
    if (!force && _defaultAutoPlayStarted && _current != null) return;
    _defaultAutoPlayStarted = true;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final track = await _resolveDefaultTrack();
      if (!force && _userPaused) {
        _loading = false;
        notifyListeners();
        return;
      }
      _queue = [track.song];
      await _playResolved(track.song, loop: true, url: track.url);
    } on MjApiException {
      _loading = false;
      _error = '默认背景曲暂时无法播放';
      notifyListeners();
    } catch (_) {
      _loading = false;
      _error = '默认背景曲暂时无法播放';
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    final audio = _ensureAudio();
    if (_playing) {
      _userPaused = true;
      _pausedByLifecycle = false;
      await audio.pause();
      _playing = false;
      notifyListeners();
    } else {
      _userPaused = false;
      _pausedByLifecycle = false;
      if (_current == null) {
        await ensureDefaultTrackAutoPlay();
        return;
      }
      if (_loopingDefault && _defaultUrl != null && _position == Duration.zero) {
        await audio.setUrl(_defaultUrl!);
      }
      await audio.play();
      _playing = true;
      notifyListeners();
    }
  }

  /// 切到桌面或后台时立刻暂停；回到前台时仅在用户未手动暂停时续播。
  void handleAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(_pauseForBackground());
      case AppLifecycleState.resumed:
        unawaited(_resumeFromBackground());
      case AppLifecycleState.inactive:
        break;
    }
  }

  Future<void> _pauseForBackground() async {
    if (!_playing && !_loading) return;
    _pausedByLifecycle = true;
    try {
      final audio = _audio;
      if (audio != null) {
        await audio.pause();
      }
    } catch (_) {}
    _playing = false;
    notifyListeners();
  }

  Future<void> _resumeFromBackground() async {
    if (_userPaused) return;
    if (!_pausedByLifecycle) return;
    _pausedByLifecycle = false;
    if (_current == null) return;
    try {
      final audio = _ensureAudio();
      await audio.play();
      _playing = true;
      notifyListeners();
    } catch (_) {}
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
      final audio = _ensureAudio();
      await audio.seek(clamped);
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

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    super.dispose();
  }
}
