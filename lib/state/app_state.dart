/// 全局应用状态。
///
/// 只放**跨页面共享**的东西：会话、积分、历史命盘、偏好设置。
/// 页面内部的临时状态一律留在页面自己的 `State` 里，
/// 否则这个类会变成什么都装的垃圾桶——网页版的 Context 就是这么烂掉的。
///
/// 用 `ChangeNotifier` + `InheritedNotifier`，不引第三方状态管理库：
/// 全局状态就这几项，多引一个库只会多一套心智负担。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_flavor.dart';
import '../design/tokens.dart';
import 'remote_config.dart';
import '../engine/lunar_impl.dart';
import '../engine/lunar_bridge.dart';
import '../engine/types.dart';
import '../remote/api_client.dart';
import '../remote/auth_api.dart';
import '../remote/history_api.dart';
import '../remote/my_chart_api.dart';
import '../core/smart_model_select.dart';
import 'stores.dart';
import 'perf.dart';
import 'haptics.dart';
import 'l10n.dart';

/// 命盘记录上的置顶、分组标签与术数来源。旧 JSON 缺字段时全部回落到默认值。
class BirthHistoryFlags {
  const BirthHistoryFlags({this.pinned = false, this.tag = '', this.kind = ''});

  final bool pinned;
  final String tag;

  /// ziwei / bazi / vedic / heming；空字符串表示旧记录未标注来源。
  final String kind;

  BirthHistoryFlags copyWith({bool? pinned, String? tag, String? kind}) =>
      BirthHistoryFlags(
        pinned: pinned ?? this.pinned,
        tag: tag ?? this.tag,
        kind: kind ?? this.kind,
      );
}

/// 回收站里的一条命盘出生档案。
class BirthTrashEntry {
  const BirthTrashEntry({
    required this.birth,
    required this.deletedAt,
    this.pinned = false,
    this.tag = '',
    this.kind = '',
  });

  final BirthInfo birth;

  /// 删除时间（毫秒时间戳）
  final int deletedAt;

  final bool pinned;
  final String tag;
  final String kind;

  BirthHistoryFlags get flags =>
      BirthHistoryFlags(pinned: pinned, tag: tag, kind: kind);
}

/// 应用状态
/// 持续掉帧时的提示事件（由 [RootShell] 监听并弹出温和提示）。
class MjJankPrompt {
  const MjJankPrompt({
    required this.isAutoDowngraded,
    required this.fromLevel,
    required this.toLevel,
    required this.createdAt,
  });

  /// true = 自动模式已直接降低一档；false = 手动模式建议用户降低一档
  final bool isAutoDowngraded;
  final int fromLevel;
  final int toLevel;
  final DateTime createdAt;
}

/// 将 7 档统一画质与特效档位（0/20/35/50/65/80/100）同步映射为 [PerfTier]。
PerfTier glassFxLevelToPerfTier(int level) {
  if (level <= 0) return PerfTier.ultralow;
  if (level <= 20) return PerfTier.minimal;
  if (level <= 35) return PerfTier.low;
  if (level <= 50) return PerfTier.mid;
  if (level <= 65) return PerfTier.high;
  if (level <= 80) return PerfTier.ultra;
  return PerfTier.extreme;
}

class AppState extends ChangeNotifier {
  AppState({LunarBridge? lunar, AuthApi auth = const AuthApi()})
    : lunar = lunar ?? defaultLunarBridge,
      _auth = auth {
    // 业务请求 401 时由 HTTP 层回调这里续期；并发 401 共用同一次 refresh。
    MjHttp.instance.onUnauthorized = _refreshSession;
  }

  /// 农历桥接（引擎统一入口，页面不要自己 new）
  final LunarBridge lunar;

  final AuthApi _auth;
  SharedPreferences? _prefs;

  // ---- 会话 ----
  String? _token;
  String? _refreshToken;
  MjUser? _user;
  MjRewards? _rewards;
  String? _cachedVipBadge;
  bool _booting = true;
  bool _sessionExpired = false;
  String? _lastUserEmail;

  String? get token => _token;
  MjUser? get user => _user;
  bool get isLoggedIn => (_token ?? '').isNotEmpty;
  bool get booting => _booting;

  /// 登录已过期（凭证失效且续期失败），用于温和提示重新登录；本地排盘与设置仍保留。
  bool get sessionExpired => _sessionExpired;

  /// 上次成功登录/注册的邮箱，方便过期后一键重登。
  String? get lastUserEmail => _lastUserEmail;

  /// 积分（本地缓存，登录后由服务器校正）
  double get points => _user?.points ?? 0;

  /// 积分定价与规则汇总（登录后从 /rewards 拿到；未登录为 null）
  MjRewards? get rewards => _rewards;

  /// 开屏与「我的」展示用的会员标识：当前会话优先用服务端最新状态，
  /// 开屏尚未刷新完时回退到本机缓存的最近一次服务端结果（清理缓存不会删除）。
  String? get vipBadge {
    final r = _rewards;
    if (r != null) {
      if (!r.membershipActive) return null;
      return r.membershipLevel == 2 ? 'SVIP' : 'VIP';
    }
    return _cachedVipBadge;
  }

  Future<void> _persistVipBadge(MjRewards? rw) async {
    String? badge;
    if (rw != null && rw.membershipActive) {
      badge = rw.membershipLevel == 2 ? 'SVIP' : 'VIP';
    }
    _cachedVipBadge = badge;
    try {
      if (badge == null) {
        await _prefs?.remove('mj.vipBadge');
      } else {
        await _prefs?.setString('mj.vipBadge', badge);
      }
    } catch (_) {}
  }

  // ---- 历史与上次排盘 ----
  List<BirthInfo> _history = const [];
  BirthInfo? _lastBirth;
  List<BirthTrashEntry> _historyTrash = const [];
  final Map<String, BirthHistoryFlags> _historyFlags = {};

  List<BirthInfo> get history => List.unmodifiable(_history);
  BirthInfo? get lastBirth => _lastBirth;
  List<BirthTrashEntry> get historyTrash => List.unmodifiable(_historyTrash);

  /// 当前选中的「我的命盘」。QQ 机器人会读取这一张来查个人黄历与今日运势。
  String _myChartKey = '';
  Future<void>? _myChartSyncInFlight;
  static const MyChartApi _myChartApi = MyChartApi();

  /// 当前「我的命盘」；未显式选择时回落到最近一条排盘记录。
  BirthInfo? get myChart {
    final key = _myChartKey;
    if (key.isNotEmpty) {
      for (final b in _history) {
        if (_birthKey(b) == key) return b;
      }
    }
    if (_history.isNotEmpty) return _history.first;
    return _lastBirth;
  }

  /// 当前命盘的稳定键（供选择器高亮用）。
  String? get myChartKey {
    final b = myChart;
    return b == null ? null : _birthKey(b);
  }

  /// 每日黄历当前人物：`public` 为大众黄历，其余为命盘键。
  static const String almanacPublicKey = 'public';
  String _almanacPersonKey = almanacPublicKey;
  String get almanacPersonKey => _almanacPersonKey;

  /// 已排盘人物：历史命盘优先，若上次排盘不在列表中则补上。
  List<BirthInfo> get almanacPeople {
    final seen = <String>{};
    final out = <BirthInfo>[];
    void add(BirthInfo? b) {
      if (b == null) return;
      final k = _birthKey(b);
      if (seen.add(k)) out.add(b);
    }

    for (final b in _history) {
      add(b);
    }
    add(_lastBirth);
    return out;
  }

  /// 当前选中的已排盘人物；大众黄历或人物已不在历史中时为 null。
  BirthInfo? get selectedAlmanacPerson {
    if (_almanacPersonKey.isEmpty ||
        _almanacPersonKey == almanacPublicKey) {
      return null;
    }
    for (final b in almanacPeople) {
      if (_birthKey(b) == _almanacPersonKey) return b;
    }
    return null;
  }

  /// 命盘记录的稳定键（年月日时性别）。
  static String birthHistoryKey(BirthInfo b) => _birthKey(b);

  BirthHistoryFlags birthFlags(BirthInfo b) =>
      _historyFlags[_birthKey(b)] ?? const BirthHistoryFlags();

  bool isBirthPinned(BirthInfo b) => birthFlags(b).pinned;

  String birthTag(BirthInfo b) => birthFlags(b).tag;

  String birthKind(BirthInfo b) => birthFlags(b).kind;

  static const int maxHistoryTrash = 200;

  // ---- 合盘结果（综合页其余四项的解锁条件）----
  bool _synastryDone = false;
  bool get synastryDone => _synastryDone;

  Future<void> markSynastryDone() async {
    if (_synastryDone) return;
    _synastryDone = true;
    await _prefs?.setBool('mj.synastryDone', true);
    notifyListeners();
  }

  // ---- 偏好 ----
  String? _selectedModelId;
  String? _selectedModelLabel;
  LeapMonthPolicy _leapPolicy = LeapMonthPolicy.split;

  // ---- 整体外观风格（墨金深色 / 白色淡灰）----
  MjThemeStyle _themeStyle = MjThemeStyle.ink;
  MjThemeStyle get themeStyle => _themeStyle;

  /// 阅读字号四档
  static const List<double> readingFontScales = [0.9, 1.0, 1.15, 1.3];

  double _readingFontScale = 1.0;
  bool _hapticEnabled = true;
  bool _eyeCareMode = false;

  /// 应用语言：默认中文；可在「我的 → 语言设置」切换并持久化。
  AppLang _appLang = AppLang.zh;
  AppLang get appLang => _appLang;
  bool get isEnglish => _appLang == AppLang.en;

  /// 解读长文字号倍率（0.9 / 1.0 / 1.15 / 1.3）
  double get readingFontScale => _readingFontScale;

  /// 安卓触感反馈总开关
  bool get hapticEnabled => _hapticEnabled;

  /// 护眼暖纸阅读模式
  bool get eyeCareMode => _eyeCareMode;

  /// 主界面当前栏位（0–4）：切换主题重建外壳时保持停留在「我的」等页面
  int rootTab = 0;
  void setRootTab(int index) => rootTab = index.clamp(0, 4);

  /// 把登录态与积分同步给智能选模（纯本地，不联网、不测活）。
  void _syncSmartUser() {
    final rw = _rewards;
    MjSmartRuntime.instance.user = MjSmartUserContext(
      loggedIn: isLoggedIn,
      points: isLoggedIn ? points.toDouble() : 0,
      neededPoints: rw == null ? null : rw.quick,
    );
    MjSmartRuntime.instance.quickCost = rw?.quick;
    MjSmartRuntime.instance.fullCost = rw?.full;
  }

  @override
  void notifyListeners() {
    _syncSmartUser();
    super.notifyListeners();
  }

  // ---- 画质与液态玻璃（与网页端同策略，见 perf.dart）----
  String _perfOverride = 'auto';
  int _fpsOverride = -1;
  GlassSettings _glass = GlassSettings.defaults;
  DeviceProfile? _profile;

  // ---- 画质、帧率与 7 档特效统一状态源（0/20/35/50/65/80/100%）----
  int? _manualGlassFxLevel;
  int? _downgradedGlassFxLevel;
  final List<DateTime> _jankTimestamps = <DateTime>[];
  DateTime? _lastDowngradeAt;
  DateTime? _lastJankPromptAt;
  bool _jankPromptMutedForSession = false;
  MjJankPrompt? _pendingJankPrompt;
  bool _timingsAttached = false;
  bool _jankMonitorPaused = false;
  final Set<String> _seenHints = <String>{};

  String? get selectedModelId => _selectedModelId;
  String get selectedModelLabel => (_selectedModelLabel ?? '').isNotEmpty
      ? _selectedModelLabel!
      : (selectedModelId == null ? '智能' : selectedModelId!);

  /// 画质档位选择：'auto' 或档位名
  String get perfOverride => _perfOverride;

  /// 帧率上限选择：-1 自动，0 无限制
  int get fpsOverride => _fpsOverride;
  GlassSettings get glass => _glass;
  DeviceProfile? get profile => _profile;

  /// 按机型性能算出的推荐档位（用于展示对比）。
  int get recommendedGlassFxLevel =>
      RemoteConfigService.instance.config.glassFx.recommendedLevelFor(
        _profile?.tier,
      );

  /// 自动模式实际使用的档位：在机型推荐档基础上自动降低一档，最低到 0%。
  int get autoGlassFxLevel =>
      RemoteConfigService.instance.config.glassFx.autoLevelFor(
        _profile?.tier,
      );

  /// 用户手动选择的档位；null 表示「自动（推荐）」。
  int? get manualGlassFxLevel => _manualGlassFxLevel;
  bool get isGlassFxManual => _manualGlassFxLevel != null;

  /// 期望档位（手动优先，未手动选择时走自动降一档策略）。
  int get selectedGlassFxLevel =>
      _manualGlassFxLevel ?? autoGlassFxLevel;

  /// 当前实际生效的统一画质与特效档位（受远程总开关、32 位无特效版、掉帧临时降级约束）。
  int get effectiveGlassFxLevel {
    if (kNoEffectsBuild) return 0;
    final cfg = RemoteConfigService.instance.config.glassFx;
    if (!cfg.enabled) return 0;
    final target = cfg.normalizeLevel(selectedGlassFxLevel);
    final down = _downgradedGlassFxLevel;
    if (down != null && down < target) return cfg.normalizeLevel(down);
    return target;
  }

  /// 本次运行是否因持续掉帧临时降级（不会覆盖用户手动保存的偏好）。
  bool get isGlassFxDowngraded =>
      _downgradedGlassFxLevel != null &&
      _downgradedGlassFxLevel! < selectedGlassFxLevel;

  /// 供设置页与入口卡片展示的清晰中文摘要。
  String get glassFxSummaryLabel {
    final eff = effectiveGlassFxLevel;
    final rec = recommendedGlassFxLevel;
    if (isGlassFxManual) {
      return isGlassFxDowngraded
          ? '手动：当前 $eff%（已临时降档保流畅）'
          : '手动：当前 $eff%';
    }
    if (isGlassFxDowngraded) {
      return '自动：当前 $eff%（机型推荐 $rec%，已因掉帧再降一档）';
    }
    if (rec > eff) {
      return '自动：当前 $eff%（机型推荐 $rec%，已为流畅降低一档）';
    }
    return '自动：当前 $eff%（机型推荐）';
  }

  /// 掉帧提示事件（由 [RootShell] 消费并弹出温和提示）。
  MjJankPrompt? get pendingJankPrompt => _pendingJankPrompt;
  bool get jankPromptMutedForSession => _jankPromptMutedForSession;

  /// 首次使用轻量引导是否已读。
  bool hasSeenHint(String key) => _seenHints.contains(key);

  /// 解析当前主题与档位对应的顶部导航/液态玻璃渲染参数。
  MjGlassFxLevelParams get effectiveGlassFxParams =>
      RemoteConfigService.instance.config.glassFx.resolveParams(
        style: _themeStyle,
        level: effectiveGlassFxLevel,
      );

  /// 画质档位：与统一画质/特效档位同步驱动（兼容旧手动 perfOverride）。
  PerfTier get perfTier {
    final manual = PerfTierX.byName(_perfOverride);
    if (manual != null) return manual;
    return glassFxLevelToPerfTier(effectiveGlassFxLevel);
  }

  /// 帧率上限：随统一画质与特效档位同步变化（100% 档在高刷屏可达 120 帧，其余稳健 60 帧）。
  int get fps {
    if (_fpsOverride != -1) return _fpsOverride;
    final hz = (_profile?.refreshHz ?? kDefaultFps).round();
    final cap = effectiveGlassFxLevel >= 100 ? 120 : kDefaultFps;
    return math.max(30, math.min(hz, cap));
  }

  PerfFlags get perfFlags => PerfFlags(
    tier: perfTier,
    fps: fps,
    glass: _glass,
    detectedTier: _profile?.tier,
    isAuto: !isGlassFxManual && _perfOverride == 'auto',
  );

  /// 兼容旧字段：低三档即「低配」
  bool get lowQuality => perfTier.index <= PerfTier.low.index;
  LeapMonthPolicy get leapPolicy => _leapPolicy;

  /// 启动时读本地缓存。每个字段独立 try/catch，单字段损坏不得中断或清空账号。
  Future<void> bootstrap() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final sp = _prefs!;

      try {
        _token = sp.getString('mj.token');
        MjHttp.instance.sessionToken = _token;
      } catch (_) {}
      try {
        _refreshToken = sp.getString('mj.refreshToken');
      } catch (_) {}
      // 先恢复缓存账号，离线或网络尚未返回时也能立刻显示昵称与积分。
      try {
        _restoreCachedUser(sp);
      } catch (_) {}
      try {
        final b = sp.getString('mj.vipBadge');
        _cachedVipBadge = (b == 'VIP' || b == 'SVIP') ? b : null;
      } catch (_) {}
      try {
        _lastUserEmail = sp.getString('mj.lastUserEmail');
        if ((_lastUserEmail == null || _lastUserEmail!.isEmpty) &&
            (_user?.email.isNotEmpty ?? false)) {
          _lastUserEmail = _user!.email;
          await sp.setString('mj.lastUserEmail', _user!.email);
        }
      } catch (_) {}

      try {
        _selectedModelId = sp.getString('mj.modelId');
      } catch (_) {}
      try {
        _selectedModelLabel = sp.getString('mj.modelLabel');
      } catch (_) {}
      // 已下线模型（v2.3.0 移除 xing4.1-preview）本地缓存自动回退「智能」，避免旧选择请求被拒
      try {
        if (_selectedModelId != null &&
            const {'xing4.1-preview|teleai'}.contains(_selectedModelId)) {
          _selectedModelId = null;
          _selectedModelLabel = null;
          sp.remove('mj.modelId');
          sp.remove('mj.modelLabel');
        }
      } catch (_) {}
      // 画质：旧版只存了一个「低配模式」开关，迁移成档位
      try {
        final po = sp.getString('mj.perfOverride');
        if (po != null && (po == 'auto' || PerfTierX.byName(po) != null)) {
          _perfOverride = po;
        } else if (sp.getBool('mj.lowQuality') == true) {
          _perfOverride = PerfTier.low.name;
        }
      } catch (_) {}
      try {
        _fpsOverride = sp.getInt('mj.fpsOverride') ?? -1;
      } catch (_) {}
      try {
        _synastryDone = sp.getBool('mj.synastryDone') ?? false;
      } catch (_) {}
      try {
        _themeStyle = sp.getString('mj.themeStyle') == 'light'
            ? MjThemeStyle.light
            : MjThemeStyle.ink;
        MjColors.apply(_themeStyle, eyeCare: _eyeCareMode);
      } catch (_) {}
      try {
        _readingFontScale = _snapReadingFontScale(
          sp.getDouble('mj.readingFontScale') ?? 1.0,
        );
      } catch (_) {}
      try {
        _hapticEnabled = sp.getBool('mj.hapticEnabled') ?? true;
        MjHaptics.enabled = _hapticEnabled;
      } catch (_) {}
      try {
        _eyeCareMode = sp.getBool('mj.eyeCareMode') ?? false;
      } catch (_) {}
      try {
        _appLang = sp.getString('mj.lang') == 'en' ? AppLang.en : AppLang.zh;
        L10n.current = _appLang;
      } catch (_) {
        _appLang = AppLang.zh;
        L10n.current = AppLang.zh;
      }
      try {
        final rawGlass = sp.getString('mj.glass');
        if (rawGlass != null && rawGlass.isNotEmpty) {
          final j = jsonDecode(rawGlass);
          if (j is Map) {
            _glass = GlassSettings.fromJson(Map<String, dynamic>.from(j));
          }
        }
      } catch (_) {
        // 坏 JSON 用默认值
      }
      try {
        final savedLvl = sp.getInt('mj.glassFxLevel');
        if (savedLvl != null && kGlassFxLevels.contains(savedLvl)) {
          _manualGlassFxLevel = savedLvl;
        }
      } catch (_) {}
      try {
        final seen = sp.getStringList('mj.seenHints');
        if (seen != null) {
          _seenHints
            ..clear()
            ..addAll(seen);
        }
      } catch (_) {}
      try {
        _profile = detectProfile();
      } catch (_) {
        // 测试环境没有视图信息，保持 null（档位回退 mid）
      }
      try {
        final lp = sp.getString('mj.leapPolicy');
        if (lp != null) {
          _leapPolicy = LeapMonthPolicy.values.firstWhere(
            (e) => e.name == lp,
            orElse: () => LeapMonthPolicy.split,
          );
        }
      } catch (_) {}

      try {
        final rawHistory = sp.getString('mj.history');
        if (rawHistory != null && rawHistory.isNotEmpty) {
          final decoded = _decodeHistory(rawHistory);
          _history = decoded.births;
          _historyFlags
            ..clear()
            ..addAll(decoded.flags);
          if (_history.isNotEmpty) _lastBirth = _history.first;
        }
      } catch (_) {}
      try {
        final rawLast = sp.getString('mj.lastBirth');
        if (rawLast != null && rawLast.isNotEmpty) {
          _lastBirth = _decodeBirth(jsonDecode(rawLast)) ?? _lastBirth;
        }
      } catch (_) {}
      try {
        final rawTrash = sp.getString('mj.historyTrash');
        if (rawTrash != null && rawTrash.isNotEmpty) {
          _historyTrash = _decodeHistoryTrash(rawTrash);
        }
      } catch (_) {}
      try {
        final person = sp.getString('mj.almanacPersonKey');
        if (person != null && person.isNotEmpty) {
          _almanacPersonKey = person;
        }
      } catch (_) {}
      try {
        final myKey = sp.getString('mj.myChartKey');
        if (myKey != null && myKey.isNotEmpty) _myChartKey = myKey;
      } catch (_) {}

      // 有 token 就补一次账户信息；失败不踢人（可能只是离线）
      if (isLoggedIn) {
        unawaited(refreshUser().then((_) async {
          await syncHistoryFromCloud();
          await syncMyChartWithCloud();
        }));
      }
    } catch (_) {
      // SharedPreferences 整体失败时仍结束启动，避免卡在开屏
    } finally {
      _booting = false;
      notifyListeners();
    }
  }

  // -------------------------------------------------------------------
  // 会话
  // -------------------------------------------------------------------

  Future<void> login({required String email, required String password}) async {
    final r = await _auth.login(email: email, password: password);
    _token = r.token;
    MjHttp.instance.sessionToken = _token;
    _refreshToken = r.refreshToken;
    _user = r.user ?? await _auth.me(r.token);
    _sessionExpired = false;
    await _prefs?.setString('mj.token', r.token);
    if (r.refreshToken != null) {
      await _prefs?.setString('mj.refreshToken', r.refreshToken!);
    }
    await _rememberLastUserEmail(_user?.email ?? email);
    await _persistCachedUser();
    notifyListeners();
    unawaited(syncHistoryFromCloud());
    unawaited(syncMyChartWithCloud());
  }

  Future<void> register({
    required String email,
    required String password,
    required String inviteCode,
    required String captchaToken,
    required String captchaAnswer,
    String? nickname,
  }) async {
    final r = await _auth.register(
      email: email,
      password: password,
      inviteCode: inviteCode,
      captchaToken: captchaToken,
      captchaAnswer: captchaAnswer,
      nickname: nickname,
    );
    _token = r.token;
    MjHttp.instance.sessionToken = _token;
    _refreshToken = r.refreshToken;
    _user = r.user ?? await _auth.me(r.token);
    _sessionExpired = false;
    await _prefs?.setString('mj.token', r.token);
    if (r.refreshToken != null) {
      await _prefs?.setString('mj.refreshToken', r.refreshToken!);
    }
    await _rememberLastUserEmail(_user?.email ?? email);
    await _persistCachedUser();
    notifyListeners();
    unawaited(refreshUser());
    unawaited(syncHistoryFromCloud());
    unawaited(syncMyChartWithCloud());
  }

  Future<void> logout() async {
    await _clearSession(expired: false);
  }

  /// 关掉登录过期提示条（不改变登录态）。
  void dismissSessionExpired() {
    if (!_sessionExpired) return;
    _sessionExpired = false;
    notifyListeners();
  }

  /// 把云端历史拉下来并入本机（登录后 / 启动时已登录）。
  /// 失败不影响本地使用。
  Future<void> syncHistoryFromCloud() async {
    final t = _token;
    final scope = _user?.id ?? '';
    if ((t ?? '').isEmpty || scope.isEmpty) return;
    try {
      final items = await const HistoryApi().fetch(t!);
      await HistoryStore.merge(items, scope: scope);
    } catch (_) {
      // 云端不可用时保持本地历史
    }
  }

  /// access token 过期时用 refresh token 续期；成功返回新 token，失败返回 null。
  Future<String?> _tryRefresh() async {
    final rt = _refreshToken;
    if (rt == null || rt.isEmpty) return null;
    try {
      final r = await _auth.refresh(rt);
      _token = r.token;
      MjHttp.instance.sessionToken = _token;
      if (r.refreshToken != null) _refreshToken = r.refreshToken;
      await _prefs?.setString('mj.token', r.token);
      if (r.refreshToken != null) {
        await _prefs?.setString('mj.refreshToken', r.refreshToken!);
      }
      return r.token;
    } catch (_) {
      return null;
    }
  }

  Future<String?>? _refreshInFlight;

  /// 并发多个 401 只发一次 refresh，共用同一个 Future。
  Future<String?> _refreshSession() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;
    late final Future<String?> created;
    created = _tryRefresh().whenComplete(() {
      if (identical(_refreshInFlight, created)) {
        _refreshInFlight = null;
      }
    });
    _refreshInFlight = created;
    return created;
  }

  /// 发送重置密码验证码（不需要登录态）
  Future<void> forgotPassword(String email) => _auth.forgot(email);

  /// 邮箱验证码 + 新密码重置密码
  Future<void> resetPasswordWithCode({
    required String email,
    required String code,
    required String password,
  }) => _auth.resetPasswordCode(email: email, code: code, password: password);

  /// 刷新账户与积分
  Future<void> refreshUser() async {
    final t = _token;
    if ((t ?? '').isEmpty) return;
    try {
      final u = await _auth.me(t!);
      if (u != null) {
        // 积分单独取一次，me 里不一定带
        var p = u.points;
        try {
          final rw = await _auth.rewards(t);
          if (rw != null) {
            _rewards = rw;
            await _persistVipBadge(rw);
            p = rw.balance;
          } else {
            p = await _auth.points(t);
          }
        } catch (_) {
          // 积分接口挂了不影响登录态
        }
        _user = MjUser(
          id: u.id,
          email: u.email,
          nickname: u.nickname,
          points: p,
          createdAt: u.createdAt,
        );
        await _persistCachedUser();
        notifyListeners();
      }
    } on MjApiException catch (e) {
      // 仅 401 才视为 token 失效；403 / 5xx / 限流一律保留现有登录态。
      if (e.statusCode == 401) {
        // 先尝试用 refresh token 续期，成功就当没发生（否则用户会「登录信息没了」）
        final fresh = await _refreshSession();
        if (fresh != null) {
          try {
            final u = await _auth.me(fresh);
            if (u != null) {
              _user = u;
              await _persistCachedUser();
              notifyListeners();
            }
          } catch (_) {
            // 续期成功但账户接口暂时失败：保留新 token 与现有用户缓存
          }
          return;
        }
        // 401 且 refresh 也失败：只清登录凭证，本地排盘/设置/历史一条不丢
        await _clearSession(expired: true);
      }
    } catch (_) {
      // 网络问题、超时或其他非 401 错误：保持 token / refreshToken / user
    }
  }

  /// 用服务端返回的最新积分立刻刷新本地余额，供搜索扣费后同步「我的」页。
  Future<void> applyPointsBalance(double balance) async {
    final u = _user;
    if (u == null) return;
    if (u.points == balance) return;
    _user = MjUser(
      id: u.id,
      email: u.email,
      nickname: u.nickname,
      points: balance,
      createdAt: u.createdAt,
    );
    await _persistCachedUser();
    notifyListeners();
  }

  /// 只清理登录凭证（token / refreshToken / cachedUser）。
  ///
  /// **绝不触碰**本地排盘、主题、画质、阅读偏好、草稿、起课历史、
  /// AI 解读历史和 [mj.lastUserEmail]。
  Future<void> _clearSession({bool expired = false}) async {
    _token = null;
    MjHttp.instance.sessionToken = null;
    _refreshToken = null;
    _user = null;
    _rewards = null;
    _cachedVipBadge = null;
    _sessionExpired = expired;
    await _prefs?.remove('mj.token');
    await _prefs?.remove('mj.refreshToken');
    await _prefs?.remove('mj.cachedUser');
    await _prefs?.remove('mj.vipBadge');
    notifyListeners();
  }

  Future<void> _rememberLastUserEmail(String? email) async {
    final v = (email ?? '').trim();
    if (v.isEmpty) return;
    _lastUserEmail = v;
    _sessionExpired = false;
    await _prefs?.setString('mj.lastUserEmail', v);
  }

  void _restoreCachedUser(SharedPreferences sp) {
    if (!isLoggedIn) return;
    try {
      final raw = sp.getString('mj.cachedUser');
      if (raw == null || raw.isEmpty) return;
      final user = MjUser.tryParse(jsonDecode(raw));
      if (user != null) _user = user;
    } catch (_) {
      // 坏缓存不影响 token 与其它本地数据
    }
  }

  Future<void> _persistCachedUser() async {
    final u = _user;
    if (u == null) {
      await _prefs?.remove('mj.cachedUser');
      return;
    }
    _sessionExpired = false;
    if (u.email.isNotEmpty) {
      _lastUserEmail = u.email;
      await _prefs?.setString('mj.lastUserEmail', u.email);
    }
    try {
      await _prefs?.setString(
        'mj.cachedUser',
        jsonEncode({
          'id': u.id,
          'email': u.email,
          if (u.nickname != null) 'nickname': u.nickname,
          'points': u.points,
          if (u.createdAt != null) 'createdAt': u.createdAt!.toIso8601String(),
        }),
      );
    } catch (_) {
      // 缓存写入失败不影响当前登录态
    }
  }

  // -------------------------------------------------------------------
  // 历史与上次排盘
  // -------------------------------------------------------------------

  /// 记住每日黄历当前人物，主页卡片与详览页共用。
  Future<void> setAlmanacPersonKey(String key) async {
    final next = (key.isEmpty) ? almanacPublicKey : key;
    if (_almanacPersonKey == next) return;
    _almanacPersonKey = next;
    notifyListeners();
    try {
      final sp = _prefs ?? await SharedPreferences.getInstance();
      _prefs ??= sp;
      await sp.setString('mj.almanacPersonKey', next);
    } catch (_) {}
  }

  /// 选择「我的命盘」，立即保存并同步到账号（QQ 机器人随后可读取）。
  Future<void> setMyChart(BirthInfo birth) async {
    final key = _birthKey(birth);
    _myChartKey = key;
    notifyListeners();
    try {
      final sp = _prefs ?? await SharedPreferences.getInstance();
      _prefs ??= sp;
      await sp.setString('mj.myChartKey', key);
      await sp.setString('mj.lastBirth', jsonEncode(_encodeBirth(birth)));
    } catch (_) {}
    await _pushMyChartToCloud();
  }

  /// 清除「我的命盘」选择（不删除本地排盘记录）。
  Future<void> clearMyChart() async {
    _myChartKey = '';
    notifyListeners();
    try {
      final sp = _prefs ?? await SharedPreferences.getInstance();
      _prefs ??= sp;
      await sp.remove('mj.myChartKey');
    } catch (_) {}
    await _pushMyChartToCloud();
  }

  Future<void> _pushMyChartToCloud() async {
    final t = _token;
    if ((t ?? '').isEmpty) return;
    final b = myChart;
    try {
      await _myChartApi.save(t!, b == null ? null : _encodeBirth(b));
    } catch (_) {
      // 离线时保留本地选择，下次登录/启动时自动补同步
    }
  }

  /// 登录/启动后与云端对齐「我的命盘」：云端有而本地没有时采用云端，
  /// 否则把本地选择（或最近一条排盘）补传到服务器。失败不影响本地使用。
  Future<void> syncMyChartWithCloud() async {
    final t = _token;
    if ((t ?? '').isEmpty) return;
    final running = _myChartSyncInFlight;
    if (running != null) return running;
    late final Future<void> task;
    task = () async {
      try {
        final remote = await _myChartApi.fetch(t!);
        final rb = remote == null ? null : _decodeBirth(remote);
        final local = myChart;
        if (rb != null && local == null) {
          final key = _birthKey(rb);
          _myChartKey = key;
          _history = [rb, ..._history.where((b) => _birthKey(b) != key)];
          if (_history.length > 50) {
            _history = _history.sublist(0, 50);
            final keep = {for (final b in _history) _birthKey(b)};
            _historyFlags.removeWhere((k, _) => !keep.contains(k));
          }
          await _persistHistory();
          try {
            final sp = _prefs ?? await SharedPreferences.getInstance();
            _prefs ??= sp;
            await sp.setString('mj.myChartKey', key);
          } catch (_) {}
          notifyListeners();
        } else if (local != null) {
          await _myChartApi.save(t!, _encodeBirth(local));
        }
      } catch (_) {
        // 云端不可用时保持本地数据
      }
    }();
    _myChartSyncInFlight = task;
    try {
      await task;
    } finally {
      if (identical(_myChartSyncInFlight, task)) _myChartSyncInFlight = null;
    }
  }

  Future<void> rememberBirth(BirthInfo birth, {String? kind}) async {
    _lastBirth = birth;
    // 同一人（年月日时性别相同）只留最新一条，避免历史页刷屏
    final key = _birthKey(birth);
    final prev = _historyFlags[key] ?? const BirthHistoryFlags();
    _historyFlags[key] = prev.copyWith(
      kind: (kind != null && kind.isNotEmpty) ? kind : prev.kind,
    );
    _history = [birth, ..._history.where((b) => _birthKey(b) != key)];
    if (_history.length > 50) {
      final kept = _history.sublist(0, 50);
      final keepKeys = {for (final b in kept) _birthKey(b)};
      _historyFlags.removeWhere((k, _) => !keepKeys.contains(k));
      _history = kept;
    }

    await _prefs?.setString('mj.lastBirth', jsonEncode(_encodeBirth(birth)));
    await _persistHistory();
    // 同一人重新排盘后，回收站里旧的同人记录不再重复保留
    if (_historyTrash.any((e) => _birthKey(e.birth) == key)) {
      _historyTrash = _historyTrash
          .where((e) => _birthKey(e.birth) != key)
          .toList();
      await _persistHistoryTrash();
    }
    notifyListeners();
  }

  Future<void> _persistHistory() async {
    await _prefs?.setString(
      'mj.history',
      jsonEncode([for (final b in _history) _encodeHistoryBirth(b)]),
    );
  }

  Future<void> _persistHistoryTrash() async {
    await _prefs?.setString(
      'mj.historyTrash',
      jsonEncode([
        for (final e in _historyTrash)
          {
            'deletedAt': e.deletedAt,
            'birth': _encodeBirth(e.birth),
            if (e.pinned) 'pinned': true,
            if (e.tag.isNotEmpty) 'tag': e.tag,
            if (e.kind.isNotEmpty) 'kind': e.kind,
          },
      ]),
    );
  }

  /// 切换命盘记录的置顶收藏。
  Future<void> toggleBirthPin(BirthInfo birth) async {
    final key = _birthKey(birth);
    if (!_history.any((b) => _birthKey(b) == key)) return;
    final prev = _historyFlags[key] ?? const BirthHistoryFlags();
    _historyFlags[key] = prev.copyWith(pinned: !prev.pinned);
    await _persistHistory();
    notifyListeners();
  }

  /// 更新命盘记录的自定义分组标签。
  Future<void> setBirthTag(BirthInfo birth, String tag) async {
    final key = _birthKey(birth);
    if (!_history.any((b) => _birthKey(b) == key)) return;
    final prev = _historyFlags[key] ?? const BirthHistoryFlags();
    _historyFlags[key] = prev.copyWith(tag: tag.trim());
    await _persistHistory();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    if (_history.isNotEmpty) {
      await removeHistories(List<BirthInfo>.from(_history));
    }
    _lastBirth = null;
    await _prefs?.remove('mj.lastBirth');
    notifyListeners();
  }

  /// 删除一条排盘记录（按同一人 key 匹配，移入回收站）；若删的是上次排盘，顺延到最新一条。
  Future<void> removeHistory(BirthInfo birth) => removeHistories([birth]);

  /// 批量删除排盘记录（移入回收站）；若上次排盘被删，顺延到剩余最新一条。
  Future<void> removeHistories(Iterable<BirthInfo> births) async {
    final keys = births.map(_birthKey).toSet();
    if (keys.isEmpty) return;
    final myBefore = myChart;
    final myRemoved = myBefore != null && keys.contains(_birthKey(myBefore));
    final removed = _history.where((b) => keys.contains(_birthKey(b))).toList();
    if (removed.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final nextTrash = <BirthTrashEntry>[
      for (final b in removed)
        BirthTrashEntry(
          birth: b,
          deletedAt: now,
          pinned: birthFlags(b).pinned,
          tag: birthFlags(b).tag,
          kind: birthFlags(b).kind,
        ),
      ..._historyTrash.where((e) => !keys.contains(_birthKey(e.birth))),
    ];
    _historyTrash = nextTrash.take(maxHistoryTrash).toList();
    await _persistHistoryTrash();

    final next = _history.where((b) => !keys.contains(_birthKey(b))).toList();
    _history = next;
    for (final k in keys) {
      _historyFlags.remove(k);
    }
    if (_lastBirth != null && keys.contains(_birthKey(_lastBirth!))) {
      _lastBirth = next.isEmpty ? null : next.first;
      if (_lastBirth == null) {
        await _prefs?.remove('mj.lastBirth');
      } else {
        await _prefs?.setString(
          'mj.lastBirth',
          jsonEncode(_encodeBirth(_lastBirth!)),
        );
      }
    }
    if (keys.contains(_myChartKey)) {
      _myChartKey = next.isEmpty ? '' : _birthKey(next.first);
      if (_myChartKey.isEmpty) {
        await _prefs?.remove('mj.myChartKey');
      } else {
        await _prefs?.setString('mj.myChartKey', _myChartKey);
      }
    }
    await _persistHistory();
    notifyListeners();
    if (myRemoved) unawaited(_pushMyChartToCloud());
  }

  /// 从回收站恢复命盘记录；恢复后回到历史列表最前，并保留原来的出生信息。
  Future<void> restoreHistoryTrash(Iterable<BirthTrashEntry> entries) async {
    final keys = entries.map((e) => _birthKey(e.birth)).toSet();
    if (keys.isEmpty) return;
    final picked = _historyTrash
        .where((e) => keys.contains(_birthKey(e.birth)))
        .toList();
    if (picked.isEmpty) return;
    final restored = [for (final e in picked) e.birth];
    for (final e in picked) {
      _historyFlags[_birthKey(e.birth)] = e.flags;
    }
    _history = [
      ...restored,
      ..._history.where((b) => !keys.contains(_birthKey(b))),
    ];
    if (_history.length > 50) {
      final kept = _history.sublist(0, 50);
      final keepKeys = {for (final b in kept) _birthKey(b)};
      _historyFlags.removeWhere((k, _) => !keepKeys.contains(k));
      _history = kept;
    }
    _historyTrash = _historyTrash
        .where((e) => !keys.contains(_birthKey(e.birth)))
        .toList();
    _lastBirth ??= _history.isEmpty ? null : _history.first;
    await _persistHistory();
    if (_lastBirth != null) {
      await _prefs?.setString(
        'mj.lastBirth',
        jsonEncode(_encodeBirth(_lastBirth!)),
      );
    }
    await _persistHistoryTrash();
    notifyListeners();
  }

  /// 彻底删除回收站中的命盘记录（不可恢复）。
  Future<void> purgeHistoryTrash(Iterable<BirthTrashEntry> entries) async {
    final keys = entries.map((e) => _birthKey(e.birth)).toSet();
    if (keys.isEmpty) return;
    _historyTrash = _historyTrash
        .where((e) => !keys.contains(_birthKey(e.birth)))
        .toList();
    await _persistHistoryTrash();
    notifyListeners();
  }

  /// 清空命盘记录回收站。
  Future<void> emptyHistoryTrash() async {
    _historyTrash = const [];
    await _persistHistoryTrash();
    notifyListeners();
  }

  // -------------------------------------------------------------------
  // 偏好
  // -------------------------------------------------------------------

  /// 选择模型；[id] 为 null 或 '__smart__' 表示「智能」（自动换源）。
  Future<void> setSelectedModel(String? id, {String? label}) async {
    final real = (id == null || id.isEmpty || id == '__smart__') ? null : id;
    _selectedModelId = real;
    _selectedModelLabel = real == null ? null : label;
    if (real == null) {
      await _prefs?.remove('mj.modelId');
      await _prefs?.remove('mj.modelLabel');
    } else {
      await _prefs?.setString('mj.modelId', real);
      if (label != null) await _prefs?.setString('mj.modelLabel', label);
    }
    notifyListeners();
  }

  Future<void> setPerfOverride(String value) async {
    _perfOverride = value;
    await _prefs?.setString('mj.perfOverride', value);
    notifyListeners();
  }

  Future<void> setFpsOverride(int value) async {
    _fpsOverride = value;
    await _prefs?.setInt('mj.fpsOverride', value);
    notifyListeners();
  }

  Future<void> setGlass(GlassSettings value) async {
    _glass = value;
    await _prefs?.setString('mj.glass', jsonEncode(value.toJson()));
    notifyListeners();
  }

  /// 设置统一画质与特效档位；传 null 表示「自动（推荐）」（按机型推荐并自动降一档）。
  Future<void> setGlassFxLevel(int? level) async {
    final cfg = RemoteConfigService.instance.config.glassFx;
    final next = level == null ? null : cfg.normalizeLevel(level);
    _manualGlassFxLevel = next;
    _downgradedGlassFxLevel = null;
    _pendingJankPrompt = null;
    _jankTimestamps.clear();
    // 与旧字段同步重置为自动，确保所有画质/帧率参数由统一状态源驱动
    _perfOverride = 'auto';
    _fpsOverride = -1;
    await _prefs?.setString('mj.perfOverride', 'auto');
    await _prefs?.setInt('mj.fpsOverride', -1);
    if (next == null) {
      await _prefs?.remove('mj.glassFxLevel');
    } else {
      await _prefs?.setInt('mj.glassFxLevel', next);
    }
    notifyListeners();
  }

  /// 持续掉帧时触发临时降一档（仅本次运行生效，不覆盖用户手动持久化偏好）。
  bool autoDowngradeGlassFx({DateTime? now, bool emitPrompt = false}) {
    final cfg = RemoteConfigService.instance.config.glassFx;
    if (!cfg.enabled || !cfg.allowAutoDowngrade || !cfg.stepDown) return false;
    final cur = effectiveGlassFxLevel;
    if (cur <= 0) return false;
    final t = now ?? DateTime.now();
    if (_lastDowngradeAt != null &&
        t.difference(_lastDowngradeAt!).inSeconds < cfg.cooldownSeconds) {
      return false;
    }
    final next = cfg.stepDownFrom(cur);
    if (next >= cur) return false;
    _downgradedGlassFxLevel = next;
    _lastDowngradeAt = t;
    _jankTimestamps.clear();
    if (emitPrompt && !_jankPromptMutedForSession) {
      _pendingJankPrompt = MjJankPrompt(
        isAutoDowngraded: true,
        fromLevel: cur,
        toLevel: next,
        createdAt: t,
      );
      _lastJankPromptAt = t;
    }
    notifyListeners();
    return true;
  }

  /// 用户点击温和提示中的「降低一档」：临时降一档并清除提示。
  bool acceptJankDowngrade({DateTime? now}) {
    _pendingJankPrompt = null;
    final ok = autoDowngradeGlassFx(now: now, emitPrompt: false);
    if (!ok) notifyListeners();
    return ok;
  }

  /// 关闭当前掉帧提示；[muteSession] 为 true 时本次会话不再反复打扰。
  void dismissJankPrompt({bool muteSession = false}) {
    if (muteSession) _jankPromptMutedForSession = true;
    if (_pendingJankPrompt == null && !muteSession) return;
    _pendingJankPrompt = null;
    notifyListeners();
  }

  /// 重新开启本会话掉帧提示。
  void resetJankPromptMute() {
    if (!_jankPromptMutedForSession) return;
    _jankPromptMutedForSession = false;
    notifyListeners();
  }

  /// 手动恢复因掉帧临时降级的档位。
  void resetGlassFxDowngrade() {
    if (_downgradedGlassFxLevel == null) return;
    _downgradedGlassFxLevel = null;
    _pendingJankPrompt = null;
    _jankTimestamps.clear();
    notifyListeners();
  }

  /// 标记某条新手引导已看过，持久化到本地，后续不再重复出现。
  Future<void> markHintSeen(String key) async {
    if (_seenHints.contains(key)) return;
    _seenHints.add(key);
    await _prefs?.setStringList('mj.seenHints', _seenHints.toList());
    notifyListeners();
  }

  /// 记录一帧耗时：
  /// - 自动模式：窗口内卡顿达到阈值直接自动降一档，并发出轻提示；
  /// - 手动模式：不擅自改档，在冷却期满且未点「不再提示」时发出温和建议。
  void recordFrameDuration(Duration totalSpan, {DateTime? now}) {
    if (_jankMonitorPaused || kNoEffectsBuild) return;
    final cfg = RemoteConfigService.instance.config.glassFx;
    if (!cfg.enabled || !cfg.allowAutoDowngrade || effectiveGlassFxLevel <= 0) {
      return;
    }
    final budgetUs = (1000000 / cfg.fpsThreshold).round();
    if (totalSpan.inMicroseconds <= budgetUs) return;
    final t = now ?? DateTime.now();
    _jankTimestamps.add(t);
    final cutoff = t.subtract(Duration(seconds: cfg.windowSeconds));
    _jankTimestamps.removeWhere((ts) => ts.isBefore(cutoff));
    if (_jankTimestamps.length < cfg.jankFrames) return;

    if (!isGlassFxManual) {
      autoDowngradeGlassFx(now: t, emitPrompt: true);
      return;
    }
    // 手动模式：温和提示（同一会话受冷却与「不再提示」保护）
    _jankTimestamps.clear();
    if (_jankPromptMutedForSession || _pendingJankPrompt != null) return;
    if (_lastJankPromptAt != null &&
        t.difference(_lastJankPromptAt!).inSeconds <
            cfg.jankPromptCooldownSeconds) {
      return;
    }
    final cur = effectiveGlassFxLevel;
    final next = cfg.stepDownFrom(cur);
    if (next >= cur) return;
    _pendingJankPrompt = MjJankPrompt(
      isAutoDowngraded: false,
      fromLevel: cur,
      toLevel: next,
      createdAt: t,
    );
    _lastJankPromptAt = t;
    notifyListeners();
  }

  void setGlassFxMonitorPaused(bool paused) {
    _jankMonitorPaused = paused;
    if (paused) _jankTimestamps.clear();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (_jankMonitorPaused) return;
    final now = DateTime.now();
    for (final timing in timings) {
      recordFrameDuration(timing.totalSpan, now: now);
    }
  }

  void attachGlassFxJankMonitor() {
    if (_timingsAttached || kNoEffectsBuild) return;
    _timingsAttached = true;
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  void detachGlassFxJankMonitor() {
    if (!_timingsAttached) return;
    _timingsAttached = false;
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
  }

  /// 切换整体颜色风格：墨金深色（默认）/ 白色淡灰；仅保存在本机。
  Future<void> setThemeStyle(MjThemeStyle style) async {
    if (_themeStyle == style) return;
    _themeStyle = style;
    MjColors.apply(style, eyeCare: _eyeCareMode);
    await _prefs?.setString('mj.themeStyle', style.id);
    notifyListeners();
  }

  /// 清掉两项手动设置，重新检测并回到自动（网页「自动再优化一次」）
  Future<void> autoOptimize() async {
    try {
      _profile = detectProfile();
    } catch (_) {
      // 保留旧档位
    }
    _manualGlassFxLevel = null;
    _downgradedGlassFxLevel = null;
    _pendingJankPrompt = null;
    _jankPromptMutedForSession = false;
    _jankTimestamps.clear();
    _perfOverride = 'auto';
    _fpsOverride = -1;
    await _prefs?.remove('mj.glassFxLevel');
    await _prefs?.setString('mj.perfOverride', 'auto');
    await _prefs?.setInt('mj.fpsOverride', -1);
    notifyListeners();
  }

  Future<void> setLeapPolicy(LeapMonthPolicy policy) async {
    _leapPolicy = policy;
    await _prefs?.setString('mj.leapPolicy', policy.name);
    notifyListeners();
  }

  static double _snapReadingFontScale(double value) {
    var best = readingFontScales[1];
    var bestDelta = (value - best).abs();
    for (final step in readingFontScales) {
      final delta = (value - step).abs();
      if (delta < bestDelta) {
        best = step;
        bestDelta = delta;
      }
    }
    return best;
  }

  Future<void> setReadingFontScale(double value) async {
    final next = _snapReadingFontScale(value);
    if (_readingFontScale == next) return;
    _readingFontScale = next;
    await _prefs?.setDouble('mj.readingFontScale', next);
    notifyListeners();
  }

  /// 在四档字号中步进：负数为缩小，正数为放大。
  Future<void> nudgeReadingFontScale(int direction) async {
    final i = readingFontScales.indexOf(_readingFontScale);
    final idx = (i < 0 ? 1 : i) + (direction >= 0 ? 1 : -1);
    final clamped = idx.clamp(0, readingFontScales.length - 1);
    await setReadingFontScale(readingFontScales[clamped]);
  }

  Future<void> setHapticEnabled(bool value) async {
    if (_hapticEnabled == value) return;
    _hapticEnabled = value;
    MjHaptics.enabled = value;
    await _prefs?.setBool('mj.hapticEnabled', value);
    notifyListeners();
  }

  Future<void> setEyeCareMode(bool value) async {
    if (_eyeCareMode == value) return;
    _eyeCareMode = value;
    MjColors.apply(_themeStyle, eyeCare: value);
    await _prefs?.setBool('mj.eyeCareMode', value);
    notifyListeners();
  }

  Future<void> toggleEyeCareMode() => setEyeCareMode(!_eyeCareMode);

  /// 切换中英文：界面与复制模板即时生效，并保存到本机。
  Future<void> setAppLanguage(AppLang lang) async {
    if (_appLang == lang) return;
    _appLang = lang;
    L10n.current = lang;
    await _prefs?.setString('mj.lang', lang == AppLang.en ? 'en' : 'zh');
    notifyListeners();
  }

  /// 轻触感反馈；[hapticEnabled] 关闭时直接返回。
  void triggerHaptic({bool medium = false}) {
    if (!_hapticEnabled) return;
    if (medium) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  // -------------------------------------------------------------------
  // 序列化
  // -------------------------------------------------------------------

  static String _birthKey(BirthInfo b) =>
      '${b.year}-${b.month}-${b.day}-${b.hour}-${b.gender}';

  Map<String, dynamic> _encodeHistoryBirth(BirthInfo b) {
    final flags = birthFlags(b);
    return {
      ..._encodeBirth(b),
      if (flags.pinned) 'pinned': true,
      if (flags.tag.isNotEmpty) 'tag': flags.tag,
      if (flags.kind.isNotEmpty) 'kind': flags.kind,
    };
  }

  /// 供云端同步与测试使用的公开编解码包装。
  static Map<String, dynamic> encodeBirth(BirthInfo b) => _encodeBirth(b);
  static BirthInfo? decodeBirth(dynamic json) => _decodeBirth(json);

  static Map<String, dynamic> _encodeBirth(BirthInfo b) => {
    'y': b.year,
    'm': b.month,
    'd': b.day,
    'h': b.hour,
    'g': b.gender,
    if (b.name != null) 'n': b.name,
    if (b.province != null) 'prov': b.province,
    if (b.longitude != null) 'lon': b.longitude,
    if (b.city != null) 'city': b.city,
    if (b.origInput != null)
      'orig': {
        'y': b.origInput!.year,
        'm': b.origInput!.month,
        'd': b.origInput!.day,
        'h': b.origInput!.clockHour,
        'min': b.origInput!.clockMinute,
      },
  };

  static BirthInfo? _decodeBirth(dynamic json) {
    if (json is! Map) return null;
    final m = Map<String, dynamic>.from(json);
    final y = (m['y'] as num?)?.toInt();
    if (y == null) return null;
    OrigInput? orig;
    final o = m['orig'];
    if (o is Map) {
      final oy = (o['y'] as num?)?.toInt();
      if (oy != null) {
        orig = OrigInput(
          year: oy,
          month: (o['m'] as num?)?.toInt() ?? 1,
          day: (o['d'] as num?)?.toInt() ?? 1,
          clockHour: (o['h'] as num?)?.toInt() ?? 0,
          clockMinute: (o['min'] as num?)?.toInt() ?? 0,
        );
      }
    }
    return BirthInfo(
      year: y,
      month: (m['m'] as num?)?.toInt() ?? 1,
      day: (m['d'] as num?)?.toInt() ?? 1,
      hour: (m['h'] as num?)?.toInt() ?? 0,
      gender: (m['g'] as String?) ?? 'male',
      name: m['n'] as String?,
      province: m['prov'] as String?,
      longitude: (m['lon'] as num?)?.toDouble(),
      city: m['city'] as String?,
      origInput: orig,
    );
  }

  static ({List<BirthInfo> births, Map<String, BirthHistoryFlags> flags})
  _decodeHistory(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) {
        return (
          births: const <BirthInfo>[],
          flags: <String, BirthHistoryFlags>{},
        );
      }
      final births = <BirthInfo>[];
      final flags = <String, BirthHistoryFlags>{};
      for (final e in list) {
        final b = _decodeBirth(e);
        if (b == null) continue;
        births.add(b);
        if (e is Map) {
          flags[_birthKey(b)] = BirthHistoryFlags(
            pinned: e['pinned'] == true,
            tag: '${e['tag'] ?? ''}',
            kind: '${e['kind'] ?? ''}',
          );
        }
      }
      return (births: births, flags: flags);
    } catch (_) {
      return (
        births: const <BirthInfo>[],
        flags: <String, BirthHistoryFlags>{},
      );
    }
  }

  static List<BirthTrashEntry> _decodeHistoryTrash(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      final out = <BirthTrashEntry>[];
      for (final e in list) {
        if (e is! Map) continue;
        final b = _decodeBirth(e['birth']);
        if (b == null) continue;
        out.add(
          BirthTrashEntry(
            birth: b,
            deletedAt: (e['deletedAt'] as num?)?.toInt() ?? 0,
            pinned: e['pinned'] == true,
            tag: '${e['tag'] ?? ''}',
            kind: '${e['kind'] ?? ''}',
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}

/// 把 [AppState] 挂到树上。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 未挂载：请检查 main.dart 是否包裹');
    return scope!.notifier!;
  }

  /// 读取但不订阅（在 initState / 回调里用）
  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 未挂载');
    return scope!.notifier!;
  }

  /// 订阅读取；测试或局部页面未挂 AppScope 时返回 null。
  static AppState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;

  /// 不订阅读取；未挂 AppScope 时返回 null。
  static AppState? maybeRead(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()?.notifier;
}
