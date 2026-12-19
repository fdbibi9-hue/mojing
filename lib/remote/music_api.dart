/// 音乐（服务器提供，不打包）。
///
/// 接口链路（对应服务器 `app/api/music/*`）：
/// 1. `/api/music/search?keywords=&limit=` → 搜索候选
/// 2. `/api/music/url?id=&level=` → 换取播放地址（服务端签发短 token）
/// 3. `/api/music/stream?token=` 或 `/api/music/cache?token=` → 音频流（支持 Range，可拖进度）
///
/// 注意：
/// - 服务端 `/api/music/*` 有同源门禁与限流（30 次/分），请求必须带 Referer/Origin，
///   已由 `MjHttp` 统一补上。
/// - 服务端默认代理 320k mp3（`exhigh`），不把无损整首经服务器转发。
/// - 播放交给 `just_audio`，它自带 Range 与后台播放支持。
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

class MusicApi {
  const MusicApi();

  /// 搜索。
  Future<List<MusicSong>> search(String keywords, {int limit = 20}) async {
    final data = await MjHttp.instance.getJson(
      '/api/music/search',
      query: {'keywords': keywords, 'limit': '$limit'},
    );
    final list = _asList(data);
    return list
        .map((e) => MusicSong.fromJson(e as Map<String, dynamic>))
        .where((s) => s.id > 0)
        .toList();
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
