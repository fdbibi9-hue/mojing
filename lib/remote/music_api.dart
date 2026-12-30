/// 音乐（服务器提供，不打包）。
///
/// 接口链路（对应服务器 `app/api/music/*`）：
/// 1. `/api/music/search?keywords=&limit=` → 搜索候选（需登录，每次消耗积分）
/// 2. `/api/music/url?id=&level=` → 换取播放地址（服务端签发短 token）
/// 3. `/api/music/stream?token=` 或 `/api/music/cache?token=` → 音频流（支持 Range，可拖进度）
/// 4. `/api/music/default` → 默认背景曲《空山•野马》（零积分、无需登录）
///
/// 注意：
/// - 服务端 `/api/music/*` 有同源门禁与限流（30 次/分），请求必须带 Referer/Origin，
///   已由 `MjHttp` 统一补上。
/// - 已登录时 `MjHttp` 会自动携带 `x-auth-token`。
/// - 服务端默认代理 320k mp3（`exhigh`），不把无损整首经服务器转发。
/// - 播放交给 `just_audio`，它自带 Range 与后台播放支持。
/// - 音乐仅支持在线试听。
library;

import 'api_client.dart';

/// 一首歌的搜索结果
class MusicSong {
  const MusicSong({
    required this.id,
    required this.name,
    this.artists = const [],
    this.album,
    this.durationMs,
  });

  final int id;
  final String name;
  final List<String> artists;
  final String? album;
  final int? durationMs;

  String get artistText => artists.isEmpty ? '未知艺术家' : artists.join(' / ');

  factory MusicSong.fromJson(Map<String, dynamic> j) {
    final rawArtists = j['artists'] ?? j['ar'];
    final artists = <String>[];
    if (rawArtists is List) {
      for (final a in rawArtists) {
        if (a is String) {
          artists.add(a);
        } else if (a is Map && a['name'] != null) {
          artists.add('${a['name']}');
        }
      }
    }
    return MusicSong(
      id: (j['id'] as num?)?.toInt() ?? 0,
      name: '${j['name'] ?? j['title'] ?? '未命名'}',
      artists: artists,
      album: j['album'] is Map ? '${(j['album'] as Map)['name']}' : j['album']?.toString(),
      durationMs: (j['duration'] as num?)?.toInt() ?? (j['dt'] as num?)?.toInt(),
    );
  }
}

/// 搜索接口的结构化返回。
class MusicSearchResult {
  const MusicSearchResult({
    required this.songs,
    this.cost = 0,
    this.balance,
    this.vipEnabled = false,
  });

  final List<MusicSong> songs;
  final int cost;
  final int? balance;
  final bool vipEnabled;

  factory MusicSearchResult.fromJson(dynamic data) {
    final songs = _asList(data)
        .whereType<Map>()
        .map((e) => MusicSong.fromJson(Map<String, dynamic>.from(e)))
        .where((s) => s.id > 0)
        .toList();
    if (data is! Map) {
      return MusicSearchResult(songs: songs);
    }
    final map = Map<String, dynamic>.from(data);
    return MusicSearchResult(
      songs: songs,
      cost: (map['cost'] as num?)?.toInt() ?? 0,
      balance: (map['balance'] as num?)?.toInt(),
      vipEnabled: map['vipEnabled'] == true,
    );
  }
}

/// 播放地址
class MusicPlayUrl {
  const MusicPlayUrl({required this.url, required this.level, this.expiresIn});

  /// 可直接交给播放器的完整 URL（形如 https://your-server.example/api/music/stream?token=…）
  final String url;

  /// hires / lossless / exhigh / higher / standard
  final String level;

  /// token 有效期（秒），过期需重新换取
  final int? expiresIn;
}

/// 默认背景曲：开屏自动播放《空山•野马》，不走搜索扣费。
class MusicDefaultTrack {
  const MusicDefaultTrack({
    required this.song,
    required this.url,
    required this.level,
  });

  final MusicSong song;
  final String url;
  final String level;

  factory MusicDefaultTrack.fromJson(dynamic data) {
    var map = <String, dynamic>{};
    if (data is Map) {
      map = Map<String, dynamic>.from(data);
      final nested = map['data'];
      if (nested is Map) {
        map = {...map, ...Map<String, dynamic>.from(nested)};
      }
    }
    final songRaw = map['song'];
    final songMap = songRaw is Map
        ? Map<String, dynamic>.from(songRaw)
        : map;
    var song = MusicSong.fromJson(songMap);
    if (song.name.trim().isEmpty || song.name == '未命名') {
      song = MusicSong(
        id: song.id,
        name: '空山•野马',
        artists: song.artists.isEmpty ? const ['术数研习'] : song.artists,
        album: song.album,
        durationMs: song.durationMs,
      );
    }
    final url = _absoluteMusicUrl(
      '${map['url'] ?? map['playUrl'] ?? songMap['url'] ?? ''}',
    );
    if (url.isEmpty) {
      throw MjApiException(404, '/api/music/default', '没有可播放地址');
    }
    return MusicDefaultTrack(
      song: song,
      url: url,
      level: '${map['level'] ?? songMap['level'] ?? 'exhigh'}',
    );
  }
}

String _absoluteMusicUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('/')) return '$mjApiBase$trimmed';
  return trimmed;
}

class MusicApi {
  const MusicApi();

  /// 搜索（仅返回歌曲列表，兼容旧调用）。
  Future<List<MusicSong>> search(String keywords, {int limit = 20}) async {
    final result = await searchWithMeta(keywords, limit: limit);
    return result.songs;
  }

  /// 搜索并返回扣费与余额等元数据。
  Future<MusicSearchResult> searchWithMeta(
    String keywords, {
    int limit = 20,
  }) async {
    final data = await MjHttp.instance.getJson(
      '/api/music/search',
      query: {'keywords': keywords, 'limit': '$limit'},
    );
    return MusicSearchResult.fromJson(data);
  }

  /// 换播放地址。
  ///
  /// [level] 默认 exhigh（320k mp3）。服务器会对等级做白名单校验。
  Future<MusicPlayUrl> playUrl(int id, {String level = 'exhigh'}) async {
    final data = await MjHttp.instance.getJson(
      '/api/music/url',
      query: {'id': '$id', 'level': level},
    );
    if (data is! Map) {
      throw MjApiException(500, '/api/music/url', '返回结构异常');
    }
    final url = '${data['url'] ?? ''}';
    if (url.isEmpty) {
      throw MjApiException(404, '/api/music/url', '没有可播放地址');
    }
    return MusicPlayUrl(
      url: url,
      level: '${data['level'] ?? level}',
      expiresIn: (data['expiresIn'] as num?)?.toInt(),
    );
  }

  /// 默认背景曲：零积分、无需登录。
  Future<MusicDefaultTrack> fetchDefaultTrack() async {
    final data = await MjHttp.instance.getJson('/api/music/default');
    if (data == null) {
      throw MjApiException(404, '/api/music/default', '没有默认曲目');
    }
    return MusicDefaultTrack.fromJson(data);
  }
}

/// 兼容多种返回形状：{data:[...]} / {songs:[...]} / [...]
List<dynamic> _asList(dynamic data) {
  if (data is List) return data;
  if (data is Map) {
    for (final k in ['data', 'songs', 'result', 'list']) {
      final v = data[k];
      if (v is List) return v;
      if (v is Map && v['songs'] is List) return v['songs'] as List;
    }
  }
  return const [];
}
