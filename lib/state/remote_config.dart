/// 远程动态配置：模型档位、公告、更新日志、联系方式、提示文案与功能开关。
///
/// 读取顺序：内置默认值 → 本地缓存（上次成功拉取的内容）→ 服务端最新内容。
/// 启动时先用内置默认，再异步恢复缓存并在后台静默刷新，不阻塞首帧；
/// 任何网络错误、非 200 或格式异常都保留当前内容，界面永远有可用数据。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_version.dart';
import '../core/api_config.dart';
import '../data/changelog.dart';
import '../data/legal_docs.dart';
import '../data/model_tiers.dart';
import '../core/smart_model_select.dart';
import '../design/tokens.dart';
import 'perf.dart';

/// 应用内公告（服务端 `announcements`）。
class MjAnnouncement {
  const MjAnnouncement({
    required this.id,
    required this.title,
    required this.text,
    this.placement = 'home',
  });

  final String id;
  final String title;
  final String text;

  /// 展示位置：home / profile / music
  final String placement;

  static MjAnnouncement? tryParse(dynamic raw, int index) {
    if (raw is! Map || raw['enabled'] == false) return null;
    final text = _str(raw['text']);
    final title = _str(raw['title']);
    if (text.isEmpty && title.isEmpty) return null;
    final id = _str(raw['id']);
    final placement = _str(raw['placement']);
    return MjAnnouncement(
      id: id.isEmpty ? 'a$index-${title.hashCode}-${text.hashCode}' : id,
      title: title,
      text: text,
      placement: placement.isEmpty ? 'home' : placement,
    );
  }
}

/// 模型介绍页「怎么选」一条建议。
class MjHowToTip {
  const MjHowToTip({
    required this.seal,
    required this.title,
    required this.body,
  });

  final String seal;
  final String title;
  final String body;
}

/// 联系与支持信息。
class MjSupportInfo {
  const MjSupportInfo({
    required this.email,
    required this.qq,
    required this.qqGroup,
    required this.website,
    required this.downloadUrl,
  });

  final String email;
  final String qq;
  final String qqGroup;

  /// 官网域名（不含协议），如 `shushu.cyou`
  final String website;
  final String downloadUrl;

  String get websiteUrl =>
      website.startsWith('http') ? website : 'https://$website';
}

/// 一份解析完成的远程配置快照。
class MjRemoteConfig {
  const MjRemoteConfig({
    required this.modelTiers,
    required this.changelog,
    required this.announcements,
    required this.support,
    required this.musicSearchPoints,
    required this.musicReminderTitle,
    required this.musicReminderText,
    required this.defaultTrackName,
    required this.defaultTrackNote,
    required this.homeIntroTitle,
    required this.homeIntroBody,
    required this.introTitle,
    required this.introBody,
    required this.howTo,
    required this.introDisclaimer,
    required this.profileFooter,
    required this.features,
    this.smartRules = MjSmartRules.defaults,
    this.glassFx = MjGlassFxConfig.defaults,
    this.copy = const {},
    this.uiModules = MjUiModulesConfig.defaults,
    this.fullInterpret = MjFullInterpretConfig.defaults,
  });

  final List<MjModelTier> modelTiers;
  final List<MjChangelogEntry> changelog;
  final List<MjAnnouncement> announcements;
  final MjSupportInfo support;
  final int musicSearchPoints;
  final String musicReminderTitle;
  final String musicReminderText;
  final String defaultTrackName;
  final String defaultTrackNote;
  final String homeIntroTitle;
  final String homeIntroBody;
  final String introTitle;
  final String introBody;
  final List<MjHowToTip> howTo;
  final String introDisclaimer;
  final String profileFooter;
  final Map<String, bool> features;

  /// 智能选模评分规则（云端 `smartSelect` 下发，本地完整兜底）
  final MjSmartRules smartRules;

  /// 顶部悬浮导航与 7 档液态玻璃特效配置（云端 `glassFx` 下发，本地完整兜底）
  final MjGlassFxConfig glassFx;

  /// 新手引导与提示文案云端热更新字典（对应服务端 `copy` 字段）。
  final Map<String, String> copy;

  /// 综合页模块开关/排序、知识库分类展示（对应服务端 `uiModules` 字段）。
  final MjUiModulesConfig uiModules;

  /// 完整解读是否可用、按钮文字和提示语（服务端 fullInterpret 下发）。
  final MjFullInterpretConfig fullInterpret;

  /// 功能开关；服务端未下发时默认开启，保证旧行为不变。
  bool feature(String key) => features[key] ?? true;

  List<MjAnnouncement> announcementsFor(String placement) =>
      feature('announcements')
      ? announcements.where((a) => a.placement == placement).toList()
      : const [];

  /// 内置默认值：与 2.5.1 写死在客户端里的内容完全一致。
  static const MjRemoteConfig defaults = MjRemoteConfig(
    modelTiers: kModelTiers,
    changelog: kChangelog,
    announcements: [],
    support: MjSupportInfo(
      email: kSupportEmail,
      qq: kSupportQq,
      qqGroup: kSupportQqGroup,
      website: kOfficialSite,
      downloadUrl: 'https://$kOfficialSite/download.html',
    ),
    musicSearchPoints: 300,
    musicReminderTitle: '积分与试听提醒',
    musicReminderText: '搜索会消耗少量积分，具体以页面显示为准 · 仅支持在线试听',
    defaultTrackName: '空山•野马',
    defaultTrackNote: '默认背景曲《空山•野马》 · 在线试听，不占包体',
    homeIntroTitle: '一炉七档，各司其长',
    homeIntroBody:
        '「✦ 智能」自动换源、优先调度最稳的一条线；也可按需点名模型，'
        '换一种笔法看同一张盘。档位只说明适合什么，不改思考强度。',
    introTitle: '一炉七档，各司其长',
    introBody:
        '墨荆的解读由多家大模型共同支撑。默认「✦ 智能」会在后台自动换源、'
        '优先调度最稳的一条线；你也可以按需点名某个模型，换一种笔法看同一张盘。'
        '档位只说明它适合什么，不改模型的思考强度，也不影响积分价格。',
    howTo: [
      MjHowToTip(
        seal: '快',
        title: '只想快速听个大概',
        body: '选「轻羽」或直接用「智能」——短问短答，几秒出字，不拖泥带水。',
      ),
      MjHowToTip(
        seal: '常',
        title: '日常排盘解读',
        body: '「衡山」是日常主力：结构稳、术语准，看盘要点一次说清。',
      ),
      MjHowToTip(
        seal: '深',
        title: '想把一张盘读透',
        body: '「长河」写长文最见条理，「重岳」擅长复杂格局与多盘合参。',
      ),
      MjHowToTip(
        seal: '稳',
        title: '高峰期限流 / 想要备用线',
        body: '「磐石」是稳定替代通道；「汉风」的中文语感与古籍典故最贴切。',
      ),
    ],
    introDisclaimer:
        '可选模型清单会自动更新；个别模型可能因繁忙暂时不可用，'
        '此时系统会自动切到稳定通道重试，不额外扣积分。',
    profileFooter: '内容仅供传统文化研究与娱乐参考，不构成医疗、投资、法律或重大决策建议。',
    features: {
      'comprehensive.todayOverview': true,
      'comprehensive.guide': true,
      'localConclusion': true,
      'chartGuide': true,
    },
  );

  /// 把服务端 JSON 合并到 [base] 上：缺失或非法的字段逐项沿用 [base]。
  static MjRemoteConfig parse(dynamic raw, {MjRemoteConfig base = defaults}) {
    if (raw is! Map) return base;
    final j = Map<String, dynamic>.from(raw);
    final intro = _map(j['modelIntro']);
    final music = _map(j['music']);
    final musicReminder = _map(_map(j['reminders'])['music']);
    final support = _map(j['support']);
    final copy = _map(j['copy']);
    final points = music['searchPoints'];

    return MjRemoteConfig(
      modelTiers: _tiers(j['modelTiers']) ?? base.modelTiers,
      changelog: _changelog(j['changelog']) ?? base.changelog,
      announcements: j['announcements'] is List
          ? [
              for (final (i, a) in (j['announcements'] as List).indexed)
                ?MjAnnouncement.tryParse(a, i),
            ]
          : base.announcements,
      support: MjSupportInfo(
        email: _contact(support['email'], base.support.email),
        qq: _contact(support['qq'], base.support.qq),
        qqGroup: _contact(support['qqGroup'], base.support.qqGroup),
        website: _contact(support['website'], base.support.website),
        downloadUrl: _contact(support['downloadUrl'], base.support.downloadUrl),
      ),
      musicSearchPoints: points is num && points >= 0
          ? points.toInt()
          : base.musicSearchPoints,
      musicReminderTitle: _or(musicReminder['title'], base.musicReminderTitle),
      musicReminderText: _or(musicReminder['text'], base.musicReminderText),
      defaultTrackName: _or(music['defaultTrackName'], base.defaultTrackName),
      defaultTrackNote: _or(music['defaultTrackNote'], base.defaultTrackNote),
      homeIntroTitle: _or(intro['homeTitle'], base.homeIntroTitle),
      homeIntroBody: _or(intro['homeBody'], base.homeIntroBody),
      introTitle: _or(intro['pageTitle'], base.introTitle),
      introBody: _or(intro['pageBody'], base.introBody),
      howTo: _howTo(intro['howTo']) ?? base.howTo,
      introDisclaimer: _or(intro['disclaimer'], base.introDisclaimer),
      profileFooter: _or(copy['profileFooter'], base.profileFooter),
      features: j['features'] is Map
          ? {
              for (final e in (j['features'] as Map).entries)
                if (e.value is bool) '${e.key}': e.value as bool,
            }
          : base.features,
      smartRules: MjSmartRules.parse(j['smartSelect'], base: base.smartRules),
      glassFx: MjGlassFxConfig.parse(j['glassFx'], base: base.glassFx),
      copy: _parseCopyMap(j['copy'], base.copy),
      uiModules: MjUiModulesConfig.parse(j['uiModules'], base: base.uiModules),
      fullInterpret: MjFullInterpretConfig.parse(j['fullInterpret'], base: base.fullInterpret),
    );
  }

  static List<MjModelTier>? _tiers(dynamic raw) {
    if (raw is! List) return null;
    final out = <MjModelTier>[];
    for (final t in raw) {
      if (t is! Map) continue;
      final name = _str(t['name']);
      if (name.isEmpty) continue;
      final seal = _str(t['seal']);
      out.add(
        MjModelTier(
          name: name,
          seal: seal.isEmpty ? name.substring(0, 1) : seal,
          fit: _str(t['fit']),
          labels: _strings(t['labels']),
        ),
      );
    }
    return out.isEmpty ? null : out;
  }

  static List<MjChangelogEntry>? _changelog(dynamic raw) {
    if (raw is! List) return null;
    final out = <MjChangelogEntry>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final version = _str(e['version']);
      if (version.isEmpty) continue;
      out.add(
        MjChangelogEntry(
          version: version,
          date: _str(e['date']),
          title: _str(e['title']),
          items: _strings(e['items']),
        ),
      );
    }
    return out.isEmpty ? null : out;
  }

  static List<MjHowToTip>? _howTo(dynamic raw) {
    if (raw is! List) return null;
    final out = <MjHowToTip>[];
    for (final h in raw) {
      if (h is! Map) continue;
      final title = _str(h['title']);
      final body = _str(h['body']);
      if (title.isEmpty && body.isEmpty) continue;
      out.add(MjHowToTip(seal: _str(h['seal']), title: title, body: body));
    }
    return out.isEmpty ? null : out;
  }
}

String _str(dynamic v) => v is String ? v.trim() : '';

/// 联系方式类字段允许数字（如 QQ 号写成数字）。
String _contact(dynamic v, String fallback) {
  final s = v is num ? '$v' : _str(v);
  return s.isEmpty ? fallback : s;
}

String _or(dynamic v, String fallback) {
  final s = _str(v);
  return s.isEmpty ? fallback : s;
}

Map<String, String> _parseCopyMap(dynamic raw, Map<String, String> base) {
  if (raw is! Map) return base;
  final out = Map<String, String>.from(base);
  for (final e in raw.entries) {
    final k = '${e.key}'.trim();
    if (k.isEmpty || e.value == null) continue;
    final v = '${e.value}'.trim();
    if (v.isNotEmpty) out[k] = v;
  }
  return Map.unmodifiable(out);
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<String> _strings(dynamic v) => v is List
    ? [
        for (final s in v)
          if (_str(s).isNotEmpty) _str(s),
      ]
    : const [];

/// 远程配置服务（单例，可监听）。
class RemoteConfigService extends ChangeNotifier {
  RemoteConfigService._();

  static final RemoteConfigService instance = RemoteConfigService._();

  static const String path = '/api/app/remote-config';
  static const String _bodyKey = 'mj.remote_config.body';
  static const String _etagKey = 'mj.remote_config.etag';

  /// 两次后台刷新之间的最短间隔，避免频繁切前后台时重复请求。
  static const Duration minRefreshGap = Duration(seconds: 30);

  MjRemoteConfig _config = MjRemoteConfig.defaults;
  String? _etag;
  String? _cachedBody;
  bool _cacheLoaded = false;
  Future<void>? _inflight;
  DateTime? _lastRefresh;

  /// 测试注入：替换网络请求，返回 (状态码, 正文, ETag)。
  @visibleForTesting
  Future<(int, String, String?)> Function(String? etag)? fetcherOverride;

  MjRemoteConfig get config => _config;

  /// 把内置条款 / 隐私政策里的联系方式替换为当前（可能由服务端更新的）联系方式。
  /// 联系方式未变化时原文原样返回。
  String legalText(String text) {
    final s = _config.support;
    return text
        .replaceAll(kSupportEmail, s.email)
        .replaceAll(kSupportQq, s.qq)
        .replaceAll(kSupportQqGroup, s.qqGroup)
        .replaceAll('https://$kOfficialSite', s.websiteUrl)
        .replaceAll(
          kOfficialSite,
          s.website.replaceFirst(RegExp(r'^https?://'), ''),
        );
  }

  /// 从本地缓存恢复上次内容（只读磁盘，不联网）。
  Future<void> loadCache() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final body = sp.getString(_bodyKey);
      if (body == null || body.isEmpty) return;
      final parsed = MjRemoteConfig.parse(jsonDecode(body));
      _cachedBody = body;
      _etag = sp.getString(_etagKey);
      _apply(parsed);
    } catch (_) {
      // 缓存损坏：继续使用内置默认值
    }
  }

  /// 启动时调用：恢复缓存后后台刷新，不阻塞调用方。
  Future<void> start() async {
    await loadCache();
    await refresh();
  }

  /// 拉取服务端最新配置；[force] 为 true 时忽略最短间隔（下拉刷新用）。
  Future<void> refresh({bool force = false}) {
    final running = _inflight;
    if (running != null) return running;
    final last = _lastRefresh;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < minRefreshGap) {
      return Future<void>.value();
    }
    if (!isMjApiConfigured && fetcherOverride == null) {
      return Future<void>.value();
    }
    final task = _refresh().whenComplete(() => _inflight = null);
    _inflight = task;
    return task;
  }

  Future<void> _refresh() async {
    await loadCache();
    try {
      final (status, body, etag) = await (fetcherOverride ?? _fetch)(
        _cachedBody == null ? null : _etag,
      );
      _lastRefresh = DateTime.now();
      if (status == 304 || status != 200 || body.trim().isEmpty) return;
      final decoded = jsonDecode(body);
      if (decoded is! Map) return;
      final parsed = MjRemoteConfig.parse(decoded);
      _etag = etag;
      if (body != _cachedBody) {
        _cachedBody = body;
        await _save(body, etag);
      }
      _apply(parsed);
    } catch (_) {
      // 离线或服务端异常：保留缓存 / 默认值
    }
  }

  Future<void> _save(String body, String? etag) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_bodyKey, body);
      if (etag != null && etag.isNotEmpty) {
        await sp.setString(_etagKey, etag);
      } else {
        await sp.remove(_etagKey);
      }
    } catch (_) {
      // 写缓存失败不影响本次生效
    }
  }

  void _apply(MjRemoteConfig next) {
    _config = next;
    MjSmartRuntime.instance.rules = next.smartRules;
    notifyListeners();
  }

  Future<(int, String, String?)> _fetch(String? etag) async {
    const timeout = Duration(seconds: 12);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client
          .getUrl(Uri.parse('$mjApiBase$path'))
          .timeout(timeout);
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.userAgentHeader, kUserAgent)
        ..set('Referer', '$mjApiBase/');
      if (etag != null && etag.isNotEmpty) {
        req.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
      }
      final res = await req.close().timeout(timeout);
      final body = await res.transform(utf8.decoder).join().timeout(timeout);
      return (res.statusCode, body, res.headers.value(HttpHeaders.etagHeader));
    } finally {
      client.close(force: true);
    }
  }

  /// 测试用：恢复初始状态。
  @visibleForTesting
  void resetForTest() {
    _config = MjRemoteConfig.defaults;
    _etag = null;
    _cachedBody = null;
    _cacheLoaded = false;
    _inflight = null;
    _lastRefresh = null;
    fetcherOverride = null;
  }
}

/// 顶部悬浮导航与液态玻璃 7 档特效远程热更新配置（对应服务端 `glassFx` 字段）。
///
/// 任意字段缺失、类型异常或取值越界时逐项回退本地默认值，绝不崩溃。
class MjGlassFxConfig {
  const MjGlassFxConfig({
    this.enabled = true,
    this.defaultLevel = MjGlassFxDefaults.defaultLevel,
    this.levels = kGlassFxLevels,
    this.allowAutoRecommend = true,
    this.allowAutoDowngrade = true,
    this.inkParams = MjGlassFxDefaults.inkParams,
    this.lightParams = MjGlassFxDefaults.lightParams,
    this.maxBlurSigma = MjGlassFxDefaults.maxBlurSigma,
    this.fpsThreshold = 45,
    this.jankFrames = 8,
    this.windowSeconds = 5,
    this.stepDown = true,
    this.cooldownSeconds = 60,
    this.autoStepDown = 1,
    this.jankPromptCooldownSeconds = 90,
    this.lowEndLevel = 35,
    this.midLevel = 65,
    this.highEndLevel = 80,
  });

  static const MjGlassFxConfig defaults = MjGlassFxConfig();

  final bool enabled;
  final int defaultLevel;
  final List<int> levels;
  final bool allowAutoRecommend;
  final bool allowAutoDowngrade;
  final Map<int, MjGlassFxLevelParams> inkParams;
  final Map<int, MjGlassFxLevelParams> lightParams;
  final double maxBlurSigma;
  final int fpsThreshold;
  final int jankFrames;
  final int windowSeconds;
  final bool stepDown;
  final int cooldownSeconds;
  /// 自动模式下在机型推荐档基础上自动降低的档位数（默认降 1 档，最低到 0%）。
  final int autoStepDown;
  /// 掉帧温和提示的冷却秒数，避免同一会话反复打扰。
  final int jankPromptCooldownSeconds;
  final int lowEndLevel;
  final int midLevel;
  final int highEndLevel;

  /// 把任意整数规整到合法的 7 档之一。
  int normalizeLevel(int level) {
    final valid = levels.isEmpty ? kGlassFxLevels : levels;
    if (valid.contains(level)) return level;
    var best = valid.first;
    var bestDiff = (level - best).abs();
    for (final l in valid) {
      final d = (level - l).abs();
      if (d < bestDiff) {
        best = l;
        bestDiff = d;
      }
    }
    return best;
  }

  /// 根据设备检测档位返回首次进入的推荐档位。
  int recommendedLevelFor(PerfTier? detectedTier) {
    if (!enabled) return 0;
    if (!allowAutoRecommend || detectedTier == null) {
      return normalizeLevel(defaultLevel);
    }
    return switch (detectedTier) {
      PerfTier.ultralow || PerfTier.minimal || PerfTier.low =>
        normalizeLevel(lowEndLevel),
      PerfTier.mid => normalizeLevel(midLevel),
      PerfTier.high || PerfTier.ultra || PerfTier.extreme =>
        normalizeLevel(highEndLevel),
    };
  }

  /// 降 [steps] 档（默认降 1 档）；已在最低档则返回 0。
  int stepDownFrom(int currentLevel, {int steps = 1}) {
    final valid = levels.isEmpty ? kGlassFxLevels : levels;
    final norm = normalizeLevel(currentLevel);
    final idx = valid.indexOf(norm);
    if (idx <= 0 || steps <= 0) return idx <= 0 ? valid.first : norm;
    final nextIdx = (idx - steps).clamp(0, valid.length - 1);
    return valid[nextIdx];
  }

  /// 自动模式实际使用的档位：按机型性能算出推荐档，再自动降低 [autoStepDown] 档（默认 1 档），最低到 0%。
  int autoLevelFor(PerfTier? detectedTier) {
    if (!enabled) return 0;
    final rec = recommendedLevelFor(detectedTier);
    return stepDownFrom(rec, steps: autoStepDown);
  }

  /// 按主题与档位解析最终视觉参数，并强制应用 maxBlurSigma 上限。
  MjGlassFxLevelParams resolveParams({
    required MjThemeStyle style,
    required int level,
  }) {
    final table = style == MjThemeStyle.light ? lightParams : inkParams;
    final fallbackTable = style == MjThemeStyle.light
        ? MjGlassFxDefaults.lightParams
        : MjGlassFxDefaults.inkParams;
    if (!enabled || level <= 0) {
      return (table[0] ?? fallbackTable[0]!).clamped(maxBlurSigma: 0);
    }
    final norm = normalizeLevel(level);
    final raw = table[norm] ?? fallbackTable[norm] ?? fallbackTable[65]!;
    return raw.clamped(maxBlurSigma: maxBlurSigma);
  }

  static MjGlassFxConfig parse(dynamic raw, {MjGlassFxConfig base = defaults}) {
    if (raw is! Map) return base;
    final j = Map<String, dynamic>.from(raw);

    bool boolOr(dynamic v, bool fb) => v is bool ? v : fb;
    int intOr(dynamic v, int fb, {int min = 0, int max = 10000}) {
      if (v is num && v.isFinite) return v.round().clamp(min, max);
      if (v is String) {
        final p = int.tryParse(v.trim());
        if (p != null) return p.clamp(min, max);
      }
      return fb;
    }

    double doubleOr(dynamic v, double fb, {double min = 0, double max = 100}) {
      if (v is num && v.isFinite) return v.toDouble().clamp(min, max);
      if (v is String) {
        final p = double.tryParse(v.trim());
        if (p != null && p.isFinite) return p.clamp(min, max);
      }
      return fb;
    }

    // 固定 7 档，仅在服务端给出完整合法数组时采纳，否则回退 kGlassFxLevels
    var levels = base.levels;
    if (j['levels'] is List) {
      final parsed = <int>[];
      for (final item in j['levels'] as List) {
        final n = intOr(item, -1, min: 0, max: 100);
        if (n >= 0 && !parsed.contains(n)) parsed.add(n);
      }
      parsed.sort();
      if (parsed.length == 7 && parsed.first == 0 && parsed.last == 100) {
        levels = List<int>.unmodifiable(parsed);
      }
    }

    int snapLevel(dynamic v, int fb) {
      int? raw;
      if (v is int) {
        raw = v;
      } else if (v is num && v.isFinite) {
        raw = v.round();
      } else if (v is String) {
        raw = int.tryParse(v.trim());
      }
      if (raw == null) return fb;
      return levels.contains(raw) ? raw : fb;
    }

    Map<int, MjGlassFxLevelParams> parseThemeMap(
      dynamic rawMap,
      Map<int, MjGlassFxLevelParams> fallback,
    ) {
      final out = Map<int, MjGlassFxLevelParams>.from(fallback);
      if (rawMap is! Map) return Map.unmodifiable(out);
      for (final entry in rawMap.entries) {
        final lvl = int.tryParse('${entry.key}'.trim());
        if (lvl == null || !levels.contains(lvl) || entry.value is! Map) {
          continue;
        }
        final m = Map<String, dynamic>.from(entry.value as Map);
        final fb = out[lvl] ?? fallback[65]!;
        out[lvl] = MjGlassFxLevelParams(
          bgOpacity: doubleOr(m['bgOpacity'], fb.bgOpacity, min: 0.0, max: 1.0),
          blurSigma: doubleOr(m['blurSigma'], fb.blurSigma, min: 0.0, max: 40.0),
          highlight: doubleOr(m['highlight'], fb.highlight, min: 0.0, max: 1.0),
          innerShadow:
              doubleOr(m['innerShadow'], fb.innerShadow, min: 0.0, max: 1.0),
          floatShadow:
              doubleOr(m['floatShadow'], fb.floatShadow, min: 0.0, max: 1.0),
          ambient: doubleOr(m['ambient'], fb.ambient, min: 0.0, max: 1.0),
          scrollRange:
              doubleOr(m['scrollRange'], fb.scrollRange, min: 0.0, max: 1.0),
        );
      }
      return Map.unmodifiable(out);
    }

    final params = _map(j['params']);
    final limits = _map(j['limits']);
    final autoDown = _map(j['autoDowngrade']);
    final rec = _map(j['deviceRecommend']);

    return MjGlassFxConfig(
      enabled: boolOr(j['enabled'], base.enabled),
      defaultLevel: snapLevel(j['defaultLevel'], base.defaultLevel),
      levels: levels,
      allowAutoRecommend:
          boolOr(j['allowAutoRecommend'], base.allowAutoRecommend),
      allowAutoDowngrade:
          boolOr(j['allowAutoDowngrade'], base.allowAutoDowngrade),
      inkParams: parseThemeMap(params['ink'], base.inkParams),
      lightParams: parseThemeMap(params['light'], base.lightParams),
      maxBlurSigma: doubleOr(
        limits['maxBlurSigma'],
        base.maxBlurSigma,
        min: 0.0,
        max: 32.0,
      ),
      fpsThreshold:
          intOr(autoDown['fpsThreshold'], base.fpsThreshold, min: 15, max: 120),
      jankFrames:
          intOr(autoDown['jankFrames'], base.jankFrames, min: 2, max: 120),
      windowSeconds:
          intOr(autoDown['windowSeconds'], base.windowSeconds, min: 1, max: 60),
      stepDown: boolOr(autoDown['stepDown'], base.stepDown),
      cooldownSeconds: intOr(
        autoDown['cooldownSeconds'],
        base.cooldownSeconds,
        min: 5,
        max: 600,
      ),
      autoStepDown: intOr(
        autoDown['autoStepDown'] ?? rec['autoStepDown'],
        base.autoStepDown,
        min: 0,
        max: 6,
      ),
      jankPromptCooldownSeconds: intOr(
        autoDown['promptCooldownSeconds'] ?? autoDown['jankPromptCooldownSeconds'],
        base.jankPromptCooldownSeconds,
        min: 10,
        max: 1800,
      ),
      lowEndLevel: snapLevel(rec['lowEndLevel'], base.lowEndLevel),
      midLevel: snapLevel(rec['midLevel'], base.midLevel),
      highEndLevel: snapLevel(rec['highEndLevel'], base.highEndLevel),
    );
  }
}


/// 综合页模块与知识库分类的远程热更新（对应服务端 `uiModules`）。
///
/// - `comprehensiveSections`：综合页 7 大分区的 id 排序（可删减隐藏）
/// - `comprehensiveEnabled`：分区 / 卡片开关
/// - `knowledgeCategories`：知识库顶部分类 id 排序
/// 任意字段缺失时回退本地默认，客户端永远能展示完整可用界面。
class MjUiModulesConfig {
  const MjUiModulesConfig({
    required this.comprehensiveSections,
    required this.comprehensiveEnabled,
    required this.knowledgeCategories,
    this.homeSections = kDefaultHomeSections,
    this.homeEnabled = const {},
  });

  final List<String> comprehensiveSections;
  final Map<String, bool> comprehensiveEnabled;
  final List<String> knowledgeCategories;

  final List<String> homeSections;
  final Map<String, bool> homeEnabled;

  static const List<String> kDefaultCompSections = [
    'fortune',
    'talent',
    'career',
    'love',
    'health',
    'lucky',
    'compare',
  ];

  static const List<String> kDefaultHomeSections = [
    'announcements',
    'start',
    'onboarding',
    'almanac',
    'pans',
    'modelIntro',
    'records',
    'craftNote',
  ];

  static const List<String> kDefaultKnowledgeCategories = [
    'all',
    'eastern',
    'western',
    'classics',
    'ziweiStars',
    'systems',
  ];

  static const MjUiModulesConfig defaults = MjUiModulesConfig(
    comprehensiveSections: kDefaultCompSections,
    comprehensiveEnabled: {
      'todayOverview': true,
      'fortune': true,
      'talent': true,
      'career': true,
      'love': true,
      'health': true,
      'lucky': true,
      'compare': true,
    },
    knowledgeCategories: kDefaultKnowledgeCategories,
  );

  bool sectionEnabled(String id) => comprehensiveEnabled[id] ?? true;

  bool homeSectionEnabled(String id) => homeEnabled[id] ?? true;

  static MjUiModulesConfig parse(dynamic raw, {MjUiModulesConfig base = defaults}) {
    if (raw is! Map) return base;
    final j = Map<String, dynamic>.from(raw);

    List<String> listOr(dynamic v, List<String> fallback) {
      if (v is! List) return fallback;
      final out = <String>[
        for (final e in v)
          if ('$e'.trim().isNotEmpty) '$e'.trim(),
      ];
      return out.isEmpty ? fallback : List.unmodifiable(out);
    }

    final enabled = Map<String, bool>.from(base.comprehensiveEnabled);
    final enRaw = j['comprehensiveEnabled'] ?? j['enabled'];
    if (enRaw is Map) {
      for (final e in enRaw.entries) {
        final k = '${e.key}'.trim();
        if (k.isEmpty) continue;
        final v = e.value;
        if (v is bool) {
          enabled[k] = v;
        } else if (v is num) {
          enabled[k] = v != 0;
        } else if (v is String) {
          final s = v.trim().toLowerCase();
          if (s == 'true' || s == '1' || s == 'yes' || s == 'on') enabled[k] = true;
          if (s == 'false' || s == '0' || s == 'no' || s == 'off') enabled[k] = false;
        }
      }
    }

    final homeEn = Map<String, bool>.from(base.homeEnabled);
    final homeRaw = j['homeEnabled'];
    if (homeRaw is Map) {
      for (final e in homeRaw.entries) {
        final k = '${e.key}'.trim();
        if (k.isEmpty) continue;
        final v = e.value;
        if (v is bool) {
          homeEn[k] = v;
        } else if (v is num) {
          homeEn[k] = v != 0;
        } else if (v is String) {
          final t = v.trim().toLowerCase();
          if (t == 'true' || t == '1' || t == 'yes' || t == 'on') homeEn[k] = true;
          if (t == 'false' || t == '0' || t == 'no' || t == 'off') homeEn[k] = false;
        }
      }
    }

    return MjUiModulesConfig(
      comprehensiveSections: listOr(
        j['comprehensiveSections'] ?? j['sections'],
        base.comprehensiveSections,
      ),
      comprehensiveEnabled: Map.unmodifiable(enabled),
      knowledgeCategories: listOr(
        j['knowledgeCategories'] ?? j['knowledge'],
        base.knowledgeCategories,
      ),
      homeSections: listOr(j['homeSections'], base.homeSections),
      homeEnabled: Map.unmodifiable(homeEn),
    );
  }
}


/// 完整解读开放范围。服务端 fullInterpret 下发可用列表、按钮文字和提示语。
class MjFullInterpretConfig {
  const MjFullInterpretConfig({
    required this.available,
    required this.disabledLabel,
    required this.disabledHint,
  });

  final List<String>? available;
  final String disabledLabel;
  final String disabledHint;

  static const String kDisabledLabel = '完整解读 · 资料整理中';
  static const String kDisabledHint =
      '这门的书籍资料还在整理，完整解读暂时用不了。可以先用快速解读，资料补齐后会自动开放。';

  static const List<String> kDefaultAvailable = [
    'bazi', 'ziwei', 'heming', 'vedic', 'buqua', 'tarot', 'lenormand',
    'astrology', 'rune', 'runes', 'numerology', 'dice', 'astro_dice',
    'qimen', 'liuyao', 'meihua', 'huangli', 'huangji', 'xiangshu', 'xiangtu',
    'cezi', 'chenggu', 'crystal', 'daliuren', 'kabbalah', 'mengzhan', 'dream',
    'taiyi', 'bazhai', 'xuankong',
  ];

  static const MjFullInterpretConfig defaults = MjFullInterpretConfig(
    available: null,
    disabledLabel: kDisabledLabel,
    disabledHint: kDisabledHint,
  );

  bool isAvailable(String methodId) {
    final id = methodId.trim();
    if (id.isEmpty) return false;
    final list = available ?? kDefaultAvailable;
    if (list.contains(id)) return true;
    if (id == 'runes' && list.contains('rune')) return true;
    if (id == 'rune' && list.contains('runes')) return true;
    if (id == 'astro_dice' && list.contains('dice')) return true;
    if (id == 'dice' && list.contains('astro_dice')) return true;
    return false;
  }

  static MjFullInterpretConfig parse(
    dynamic raw, {
    MjFullInterpretConfig base = defaults,
  }) {
    if (raw is! Map) return base;
    final j = Map<String, dynamic>.from(raw);
    List<String>? available = base.available;
    if (j['available'] is List) {
      available = List.unmodifiable([
        for (final e in j['available'] as List)
          if ('$e'.trim().isNotEmpty) '$e'.trim(),
      ]);
    }
    String text(dynamic v, String fallback) {
      if (v is String && v.trim().isNotEmpty) return v.trim();
      return fallback;
    }
    return MjFullInterpretConfig(
      available: available,
      disabledLabel: text(j['disabledLabel'], base.disabledLabel),
      disabledHint: text(j['disabledHint'], base.disabledHint),
    );
  }
}
