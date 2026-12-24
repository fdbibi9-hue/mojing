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

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/tokens.dart';
import '../engine/lunar_impl.dart';
import '../engine/lunar_bridge.dart';
import '../engine/types.dart';
import '../remote/api_client.dart';
import '../remote/auth_api.dart';
import '../remote/history_api.dart';
import 'stores.dart';
import 'perf.dart';

/// 回收站里的一条命盘出生档案。
class BirthTrashEntry {
  const BirthTrashEntry({required this.birth, required this.deletedAt});

  final BirthInfo birth;

  /// 删除时间（毫秒时间戳）
  final int deletedAt;
}

/// 应用状态
class AppState extends ChangeNotifier {
  AppState({LunarBridge? lunar, AuthApi auth = const AuthApi()})
    : lunar = lunar ?? defaultLunarBridge,
      _auth = auth;

  /// 农历桥接（引擎统一入口，页面不要自己 new）
  final LunarBridge lunar;

  final AuthApi _auth;
  SharedPreferences? _prefs;

  // ---- 会话 ----
  String? _token;
  String? _refreshToken;
  MjUser? _user;
  MjRewards? _rewards;
  bool _booting = true;

  String? get token => _token;
  MjUser? get user => _user;
  bool get isLoggedIn => (_token ?? '').isNotEmpty;
  bool get booting => _booting;

  /// 积分（本地缓存，登录后由服务器校正）
  int get points => _user?.points ?? 0;

  /// 积分定价与规则汇总（登录后从 /rewards 拿到；未登录为 null）
  MjRewards? get rewards => _rewards;

  // ---- 历史与上次排盘 ----
  List<BirthInfo> _history = const [];
  BirthInfo? _lastBirth;
  List<BirthTrashEntry> _historyTrash = const [];

  List<BirthInfo> get history => List.unmodifiable(_history);
  BirthInfo? get lastBirth => _lastBirth;
  List<BirthTrashEntry> get historyTrash => List.unmodifiable(_historyTrash);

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

  /// 主界面当前栏位（0–4）：切换主题重建外壳时保持停留在「我的」等页面
  int rootTab = 0;
  void setRootTab(int index) => rootTab = index.clamp(0, 4);

  // ---- 画质与液态玻璃（与网页端同策略，见 perf.dart）----
  String _perfOverride = 'auto';
  int _fpsOverride = -1;
  GlassSettings _glass = GlassSettings.defaults;
  DeviceProfile? _profile;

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

  /// 当前生效的档位：手动优先；自动 = 检测档位降三档（不设中画质保底）。
  ///
  /// 2026-12-18：按用户要求恢复为在检测档位基础上自动降三档：
  /// 检测 high → 极低画质（关闭模糊/动画/柔光），检测 mid / low → 超低画质。
  /// 手动选择任意档位仍优先于自动。
  PerfTier get perfTier {
    final manual = PerfTierX.byName(_perfOverride);
    if (manual != null) return manual;
    final p = _profile;
    if (p == null) return PerfTier.mid;
    return downgradeTier(p.tier);
  }

  /// 当前生效的帧率上限：手动优先；自动 = 默认 60 帧（不超过屏幕刷新率）
  int get fps {
    if (_fpsOverride != -1) return _fpsOverride;
    final hz = (_profile?.refreshHz ?? kDefaultFps).round();
    return math.max(30, math.min(hz, kDefaultFps));
  }

  PerfFlags get perfFlags => PerfFlags(
    tier: perfTier,
    fps: fps,
    glass: _glass,
    detectedTier: _profile?.tier,
    isAuto: _perfOverride == 'auto',
  );

  /// 兼容旧字段：低三档即「低配」
  bool get lowQuality => perfTier.index <= PerfTier.low.index;
  LeapMonthPolicy get leapPolicy => _leapPolicy;

  /// 启动时读本地缓存
  Future<void> bootstrap() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final sp = _prefs!;
      _token = sp.getString('mj.token');
      _refreshToken = sp.getString('mj.refreshToken');
      _selectedModelId = sp.getString('mj.modelId');
      _selectedModelLabel = sp.getString('mj.modelLabel');
      // 已下线模型（v2.3.0 移除 xing4.1-preview）本地缓存自动回退「智能」，避免旧选择请求被拒
      if (_selectedModelId != null &&
          const {'xing4.1-preview|teleai'}.contains(_selectedModelId)) {
        _selectedModelId = null;
        _selectedModelLabel = null;
        sp.remove('mj.modelId');
        sp.remove('mj.modelLabel');
      }
      // 画质：旧版只存了一个「低配模式」开关，迁移成档位
      final po = sp.getString('mj.perfOverride');
      if (po != null && (po == 'auto' || PerfTierX.byName(po) != null)) {
        _perfOverride = po;
      } else if (sp.getBool('mj.lowQuality') == true) {
        _perfOverride = PerfTier.low.name;
      }
      _fpsOverride = sp.getInt('mj.fpsOverride') ?? -1;
      _synastryDone = sp.getBool('mj.synastryDone') ?? false;
      _themeStyle = sp.getString('mj.themeStyle') == 'light'
          ? MjThemeStyle.light
          : MjThemeStyle.ink;
      MjColors.apply(_themeStyle);
      final rawGlass = sp.getString('mj.glass');
      if (rawGlass != null && rawGlass.isNotEmpty) {
        try {
          final j = jsonDecode(rawGlass);
          if (j is Map)
            _glass = GlassSettings.fromJson(Map<String, dynamic>.from(j));
        } catch (_) {
          // 坏 JSON 用默认值
        }
      }
      try {
        _profile = detectProfile();
      } catch (_) {
        // 测试环境没有视图信息，保持 null（档位回退 mid）
      }
      final lp = sp.getString('mj.leapPolicy');
      if (lp != null) {
        _leapPolicy = LeapMonthPolicy.values.firstWhere(
          (e) => e.name == lp,
          orElse: () => LeapMonthPolicy.split,
        );
      }

      final rawHistory = sp.getString('mj.history');
      if (rawHistory != null && rawHistory.isNotEmpty) {
        _history = _decodeHistory(rawHistory);
        if (_history.isNotEmpty) _lastBirth = _history.first;
      }
      final rawLast = sp.getString('mj.lastBirth');
      if (rawLast != null && rawLast.isNotEmpty) {
        _lastBirth = _decodeBirth(jsonDecode(rawLast));
      }
      final rawTrash = sp.getString('mj.historyTrash');
      if (rawTrash != null && rawTrash.isNotEmpty) {
        _historyTrash = _decodeHistoryTrash(rawTrash);
      }

      // 有 token 就补一次账户信息；失败不踢人（可能只是离线）
      if (isLoggedIn) {
        unawaited(refreshUser().then((_) => syncHistoryFromCloud()));
      }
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
    _refreshToken = r.refreshToken;
    _user = r.user ?? await _auth.me(r.token);
    await _prefs?.setString('mj.token', r.token);
    if (r.refreshToken != null) {
      await _prefs?.setString('mj.refreshToken', r.refreshToken!);
    }
    notifyListeners();
    unawaited(syncHistoryFromCloud());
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
    _refreshToken = r.refreshToken;
    _user = r.user ?? await _auth.me(r.token);
    await _prefs?.setString('mj.token', r.token);
    if (r.refreshToken != null) {
      await _prefs?.setString('mj.refreshToken', r.refreshToken!);
    }
    notifyListeners();
    unawaited(refreshUser());
    unawaited(syncHistoryFromCloud());
  }

  Future<void> logout() async {
    _token = null;
    _refreshToken = null;
    _user = null;
    _rewards = null;
    await _prefs?.remove('mj.token');
    await _prefs?.remove('mj.refreshToken');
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
            p = rw.balance.round();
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
        notifyListeners();
      }
    } on MjApiException catch (e) {
      if (e.needsAuth) {
        // 先尝试用 refresh token 续期，成功就当没发生（否则用户会「登录信息没了」）
        final fresh = await _tryRefresh();
        if (fresh != null) {
          try {
            final u = await _auth.me(fresh);
            if (u != null) {
              _user = u;
              notifyListeners();
              return;
            }
          } catch (_) {
            // 续期后仍然失败，按失效处理
          }
        }
        // token 失效：清掉但保留历史
        _token = null;
        _refreshToken = null;
        _user = null;
        _rewards = null;
        await _prefs?.remove('mj.token');
        await _prefs?.remove('mj.refreshToken');
        notifyListeners();
      }
    } catch (_) {
      // 网络问题：保持现状
    }
  }

  // -------------------------------------------------------------------
  // 历史与上次排盘
  // -------------------------------------------------------------------

  Future<void> rememberBirth(BirthInfo birth) async {
    _lastBirth = birth;
    // 同一人（年月日时性别相同）只留最新一条，避免历史页刷屏
    final key = _birthKey(birth);
    _history = [birth, ..._history.where((b) => _birthKey(b) != key)];
    if (_history.length > 50) _history = _history.sublist(0, 50);

    await _prefs?.setString('mj.lastBirth', jsonEncode(_encodeBirth(birth)));
    await _prefs?.setString(
      'mj.history',
      jsonEncode(_history.map(_encodeBirth).toList()),
    );
    // 同一人重新排盘后，回收站里旧的同人记录不再重复保留
    if (_historyTrash.any((e) => _birthKey(e.birth) == key)) {
      _historyTrash = _historyTrash
          .where((e) => _birthKey(e.birth) != key)
          .toList();
      await _persistHistoryTrash();
    }
    notifyListeners();
  }

  Future<void> _persistHistoryTrash() async {
    await _prefs?.setString(
      'mj.historyTrash',
      jsonEncode([
        for (final e in _historyTrash)
          {'deletedAt': e.deletedAt, 'birth': _encodeBirth(e.birth)},
      ]),
    );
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
    final removed = _history.where((b) => keys.contains(_birthKey(b))).toList();
    if (removed.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final nextTrash = <BirthTrashEntry>[
      for (final b in removed) BirthTrashEntry(birth: b, deletedAt: now),
      ..._historyTrash.where((e) => !keys.contains(_birthKey(e.birth))),
    ];
    _historyTrash = nextTrash.take(maxHistoryTrash).toList();
    await _persistHistoryTrash();

    final next = _history.where((b) => !keys.contains(_birthKey(b))).toList();
    _history = next;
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
    await _prefs?.setString(
      'mj.history',
      jsonEncode(_history.map(_encodeBirth).toList()),
    );
    notifyListeners();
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
    _history = [
      ...restored,
      ..._history.where((b) => !keys.contains(_birthKey(b))),
    ];
    if (_history.length > 50) _history = _history.sublist(0, 50);
    _historyTrash = _historyTrash
        .where((e) => !keys.contains(_birthKey(e.birth)))
        .toList();
    _lastBirth ??= _history.isEmpty ? null : _history.first;
    await _prefs?.setString(
      'mj.history',
      jsonEncode(_history.map(_encodeBirth).toList()),
    );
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

  /// 切换整体颜色风格：墨金深色（默认）/ 白色淡灰；仅保存在本机。
  Future<void> setThemeStyle(MjThemeStyle style) async {
    if (_themeStyle == style) return;
    _themeStyle = style;
    MjColors.apply(style);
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
    _perfOverride = 'auto';
    _fpsOverride = -1;
    await _prefs?.setString('mj.perfOverride', 'auto');
    await _prefs?.setInt('mj.fpsOverride', -1);
    notifyListeners();
  }

  Future<void> setLeapPolicy(LeapMonthPolicy policy) async {
    _leapPolicy = policy;
    await _prefs?.setString('mj.leapPolicy', policy.name);
    notifyListeners();
  }

  // -------------------------------------------------------------------
  // 序列化
  // -------------------------------------------------------------------

  static String _birthKey(BirthInfo b) =>
      '${b.year}-${b.month}-${b.day}-${b.hour}-${b.gender}';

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

  static List<BirthInfo> _decodeHistory(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (_decodeBirth(e) case final b?) b,
      ];
    } catch (_) {
      return const [];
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
}
