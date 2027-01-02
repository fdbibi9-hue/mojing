/// 账户与会话接口。
///
/// 认证服务是独立的 NestJS（:3100），对外挂在 `/api/auth/` 前缀下。
/// 服务器日志里能看到客户端实际调的是：
/// - `GET /api/auth/v1/auth/me`
/// - `GET /api/auth/v1/rewards`
///
/// 登录/注册路径按同一命名习惯推断为 `/api/auth/v1/auth/login`、
/// `/api/auth/v1/auth/register`、`/api/auth/v1/auth/forgot`。
/// **这三个路径是唯一需要与服务器对齐的地方**，集中在常量里，
/// 改一处即可，不要散落到页面。
library;

import 'dart:convert';

import 'api_client.dart';

/// 认证接口路径
///
/// **2026-12-13 核对**：此前按「RESTful 直觉」写成 `/auth/login`，
/// 服务器实际返回 404 —— NestJS 那侧是 `/auth/email/login`。
/// 现在逐条对齐 `reference/web/lib/client/auth.ts`（网页端能登录的那一套），
/// 不再靠猜。改路径只改这里。
abstract final class AuthPaths {
  /// 邮箱或用户名登录：body 为 `{email}` 或 `{username}`
  static const String login = '/api/auth/v1/auth/email/login';

  /// 注册：body 需 `email / password / inviteCode / captchaToken / captchaAnswer`
  static const String register = '/api/auth/v1/auth/email/register';

  /// 注册人机验证题目（GET，返回 `{token, question, expiresIn}`）
  static const String captcha = '/api/auth/v1/auth/captcha';

  /// 刷新令牌
  static const String refresh = '/api/auth/v1/auth/refresh';

  static const String logout = '/api/auth/v1/auth/logout';
  static const String me = '/api/auth/v1/auth/me';
  static const String rewards = '/api/auth/v1/rewards';
  static const String checkIn = '/api/auth/v1/rewards/check-in';
  static const String ledger = '/api/auth/v1/rewards/ledger';
  static const String forgot = '/api/auth/v1/auth/forgot/password';
  static const String reset = '/api/auth/v1/auth/reset/password';
  static const String confirm = '/api/auth/v1/auth/email/confirm';
  static const String sendCode = '/api/auth/v1/auth/email/send-code';
  static const String codeLogin = '/api/auth/v1/auth/email/code-login';

  /// 重发「邮箱验证」验证码：服务端按账号状态发 purpose=verify/register 的码，
  /// 与 [confirmCode] 核销时的 purpose 对齐（[sendCode] 是登录码，不能拿来验证邮箱）。
  static const String resendVerify = '/api/auth/v1/auth/email/resend';

  /// 提交邮箱验证码（body: {email, code}）→ 验证通过后 emailVerifiedAt 落库。
  static const String confirmCode = '/api/auth/v1/auth/email/confirm-code';

  /// 注册前发送 6 位邮箱验证码（body: {email}）。
  static const String registerCode = '/api/auth/v1/auth/email/register-code';

  /// 忘记密码：邮箱验证码 + 新密码直接重置（body: {email, code, password}）。
  static const String resetPasswordCode = '/api/auth/v1/auth/reset/password-code';
}

/// 账户信息
class MjUser {
  const MjUser({
    required this.id,
    required this.email,
    this.nickname,
    this.points = 0,
    this.createdAt,
  });

  final String id;
  final String email;
  final String? nickname;
  final double points;
  final DateTime? createdAt;

  String get displayName {
    final n = nickname?.trim() ?? '';
    if (n.isNotEmpty) return n;
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }

  static MjUser? tryParse(dynamic json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    // 服务端可能把用户包在 data / user 里，逐层剥
    final node = (map['data'] is Map)
        ? Map<String, dynamic>.from(map['data'] as Map)
        : (map['user'] is Map)
            ? Map<String, dynamic>.from(map['user'] as Map)
            : map;

    final id = (node['id'] ?? node['userId'] ?? '').toString();
    final email = (node['email'] ?? '').toString();
    if (id.isEmpty && email.isEmpty) return null;

    return MjUser(
      id: id,
      email: email,
      nickname: strOf(node['nickname']) ?? strOf(node['name']),
      points: doubleOf(node['points']) ?? doubleOf(node['balance']) ?? 0,
      createdAt: DateTime.tryParse((node['createdAt'] ?? '').toString()),
    );
  }
}

/// 一条积分流水。
class MjPointTx {
  const MjPointTx({
    required this.amount,
    this.kind,
    this.note,
    this.balance,
    this.createdAt,
  });

  final double amount;
  final String? kind;
  final String? note;
  final double? balance;
  final DateTime? createdAt;

  /// 服务端 `type` 枚举 → 易懂中文。
  static const Map<String, String> _zhType = {
    'checkin': '每日签到',
    'referral_bonus': '邀请好友奖励',
    'register_bonus': '新用户注册礼',
    'signup_bonus': '新用户注册礼',
    'email_verified': '邮箱验证礼',
    'email_verify': '邮箱验证礼',
    'ai_quick': 'AI 快速解读',
    'ai_full': 'AI 完整解读',
    'ai_local': 'AI 解读',
    'ai_interpret': 'AI 解读',
    'ai': 'AI 解读',
    'heming_quick': '双人合盘 · 快速解读',
    'heming_full': '双人合盘 · 完整解读',
    'music': '音乐服务',
    'music_search': '音乐搜索',
    'redeem': '积分充值',
    'purchase': '积分充值',
    'order': '积分充值',
    'recharge': '积分充值',
    'refund': '退款返还',
    'admin_adjustment': '管理员调整',
    'admin': '管理员调整',
    'gift': '赠送积分',
    'expire': '积分过期',
    'chart': '排盘消耗',
    'local_reading': '本地解读',
    'local': '本地解读',
    'heming_chart': '双人合盘 · 排盘',
    'ai_heming': '双人合盘 · AI 解读',
    'ziwei_quick': '紫微斗数 · 快速解读',
    'ziwei_full': '紫微斗数 · 完整解读',
    'bazi_quick': '四柱八字 · 快速解读',
    'bazi_full': '四柱八字 · 完整解读',
    'vedic_quick': '吠陀占星 · 快速解读',
    'vedic_full': '吠陀占星 · 完整解读',
    'checkin_bonus': '每日签到',
    'signin': '每日签到',
    'invite_bonus': '邀请好友奖励',
    'coupon': '优惠券抵扣',
    'vip': '会员权益',
  };

  static bool _hasCjk(String s) =>
      s.runes.any((r) => r >= 0x4E00 && r <= 0x9FFF);

  /// 界面显示用的中文说明。**任何情况下都不展示英文枚举或英文备注**：
  /// 1) 中文备注（且不含英文单词）优先；2) 类型枚举映射；3) 纯中文兜底。
  String get label {
    final n = note?.trim();
    if (n != null && n.isNotEmpty && _hasCjk(n) && !RegExp(r'[A-Za-z]{2,}').hasMatch(n)) {
      return n;
    }
    final k = (kind ?? '').trim().toLowerCase();
    if (_zhType.containsKey(k)) return _zhType[k]!;
    // 兼容服务端偶发的下划线 / 大小写 / 命名变体
    final norm = k.replaceAll('-', '_').replaceAll(' ', '_');
    if (_zhType.containsKey(norm)) return _zhType[norm]!;
    if (norm.startsWith('ai_')) return 'AI 解读';
    if (norm.startsWith('music')) return '音乐服务';
    if (norm.startsWith('heming')) return '双人合盘';
    if (norm.startsWith('admin')) return '管理员调整';
    if (norm.startsWith('refund')) return '退款返还';
    if (norm.startsWith('purchase') || norm.startsWith('order')) return '积分充值';
    if (norm.contains('music')) return '音乐服务';
    if (norm.contains('heming')) return '双人合盘';
    if (norm.startsWith('ai') || norm.contains('interpret')) return 'AI 解读';
    if (norm.contains('chart') || norm.contains('doushu') || norm.contains('bazi') || norm.contains('ziwei')) return '排盘服务';
    // 未知英文标识不外露：按正负给一个易懂的兜底
    if (amount >= 0) return '获得积分';
    return '使用积分';
  }

  /// 金额旁的一句中文说明（例如 "消耗 30 积分" / "到账 3000 积分"）。
  String get amountHint => amount >= 0 ? '到账 ${fmtPoints(amount)} 积分' : '使用 ${fmtPoints(amount.abs())} 积分';

  static MjPointTx? tryParse(Map<String, dynamic> map) {
    final amount =
        doubleOf(map['amount']) ?? doubleOf(map['delta']) ?? doubleOf(map['points']);
    if (amount == null) return null;
    String? note = (map['note'] ?? map['description'] ?? map['title'])
        ?.toString()
        .trim();
    if ((note == null || note.isEmpty) && map['metadata'] is Map) {
      final meta = (map['metadata'] as Map).cast<String, dynamic>();
      for (final k in const ['note', 'title', 'desc', 'description', 'label', 'methodName', 'model']) {
        final v = meta[k]?.toString().trim();
        if (v != null && v.isNotEmpty) {
          note = v;
          break;
        }
      }
    }
    return MjPointTx(
      amount: amount,
      kind: (map['type'] ?? map['kind'] ?? map['reason'])?.toString(),
      note: note,
      balance: doubleOf(map['balance']) ?? doubleOf(map['balanceAfter']),
      createdAt: DateTime.tryParse(
        (map['createdAt'] ?? map['created_at'] ?? '').toString(),
      ),
    );
  }
}

/// 积分定价与规则（来自 /api/auth/v1/rewards 汇总）。
///
/// 服务端字段：pricing / ziweiPricing / hemingPricing 各含 chart·local·quick·full；
/// 倍率 ziweiSurcharge·hemingSurcharge；邮箱验证后折扣 discountRate；
/// 签到 checkinPoints、邀请 referralBonus。
class MjRewards {
  const MjRewards({
    required this.balance,
    required this.chart,
    required this.quick,
    required this.full,
    required this.ziweiChart,
    required this.ziweiQuick,
    required this.ziweiFull,
    this.ziweiExclusive = 0,
    required this.hemingChart,
    required this.hemingQuick,
    required this.hemingFull,
    required this.ziweiSurcharge,
    required this.hemingSurcharge,
    required this.discountRate,
    required this.emailVerified,
    required this.checkinPoints,
    required this.referralBonus,
    required this.todayCheckedIn,
    this.membershipLevel = 0,
    this.membershipName = '免费用户',
    this.membershipActive = false,
    this.membershipExpiresAt,
    this.membershipSelectedGroups = const [],
    this.dailyFreeLimit = 0,
    this.dailyFreeUsed = 0,
    this.dailyFreeRemaining = 0,
    this.membershipCheckinBonus = 0,
    this.interpretCount = 0,
    this.interpretLevel = 1,
    this.interpretLevelName = '初识',
    this.interpretNextLevel,
    this.interpretNextName,
    this.interpretNextThreshold,
    this.interpretRemaining = 0,
    this.interpretLevelOverride,
    this.levelQuickLimit = 0,
    this.levelQuickUsed = 0,
    this.levelQuickRemaining = 0,
    this.levelFullLimit = 0,
    this.levelFullUsed = 0,
    this.levelFullRemaining = 0,
    this.levelExclusiveLimit = 0,
    this.levelExclusiveUsed = 0,
    this.levelExclusiveRemaining = 0,
  });

  final double balance;
  final double chart, quick, full;
  final double ziweiChart, ziweiQuick, ziweiFull, ziweiExclusive;
  final double hemingChart, hemingQuick, hemingFull;
  final double ziweiSurcharge, hemingSurcharge, discountRate;
  final bool emailVerified;
  final double checkinPoints, referralBonus;
  final bool todayCheckedIn;

  /// 会员状态（认证服务 /api/v1/rewards 顶层字段）
  final int membershipLevel;
  final String membershipName;
  final bool membershipActive;
  final String? membershipExpiresAt;
  final List<String> membershipSelectedGroups;
  final int dailyFreeLimit;
  final int dailyFreeUsed;
  final int dailyFreeRemaining;
  final int membershipCheckinBonus;
  final int interpretCount;
  final int interpretLevel;
  final String interpretLevelName;
  final int? interpretNextLevel;
  final String? interpretNextName;
  final int? interpretNextThreshold;
  final int interpretRemaining;

  /// 解读等级每日免费额度（所有用户，按等级发放；与会员每日免费额度叠加）。
  final int? interpretLevelOverride;
  final int levelQuickLimit, levelQuickUsed, levelQuickRemaining;
  final int levelFullLimit, levelFullUsed, levelFullRemaining;
  final int levelExclusiveLimit, levelExclusiveUsed, levelExclusiveRemaining;

  int get levelFreeTotalRemaining =>
      levelQuickRemaining + levelFullRemaining + levelExclusiveRemaining;

  static Map<String, dynamic> _levelInfo(dynamic m) {
    final raw = m['interpretLevelInfo'];
    return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  }

  static int? _levelInt(Map<String, dynamic> m, String key) {
    final info = _levelInfo(m);
    return intOf(info[key] ?? m[key]);
  }

  static String? _levelStr(Map<String, dynamic> m, String key) {
    final info = _levelInfo(m);
    final v = info[key] ?? m[key];
    return v == null ? null : '$v';
  }

  static double _d(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static Map<String, dynamic> _m(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

  static MjRewards? tryParse(dynamic json) {
    if (json is! Map) return null;
    var m = Map<String, dynamic>.from(json);
    if (m['data'] is Map) m = Map<String, dynamic>.from(m['data'] as Map);
    if (m['pricing'] is! Map && m['balance'] == null) return null;
    final p = _m(m['pricing']);
    final z = _m(m['ziweiPricing']);
    final h = _m(m['hemingPricing']);
    return MjRewards(
      balance: _d(m['balance']),
      chart: _d(p['chart']),
      quick: _d(p['quick']),
      full: _d(p['full']),
      ziweiChart: _d(z['chart']),
      ziweiQuick: _d(z['quick']),
      ziweiFull: _d(z['full']),
      ziweiExclusive: _d(z['exclusive']) > 0 ? _d(z['exclusive']) : _d(z['full']) * 2,
      hemingChart: _d(h['chart']),
      hemingQuick: _d(h['quick']),
      hemingFull: _d(h['full']),
      ziweiSurcharge: _d(m['ziweiSurcharge']) == 0 ? 1 : _d(m['ziweiSurcharge']),
      hemingSurcharge: _d(m['hemingSurcharge']) == 0 ? 1 : _d(m['hemingSurcharge']),
      discountRate: m['discountRate'] == null ? 1 : _d(m['discountRate']),
      emailVerified: m['emailVerified'] == true,
      checkinPoints: _d(m['checkinPoints']),
      referralBonus: _d(m['referralBonus']),
      todayCheckedIn: m['todayCheckedIn'] == true,
      membershipLevel: intOf(m['membershipLevel']) ?? 0,
      membershipName: '${m['membershipName'] ?? '免费用户'}',
      membershipActive: m['membershipActive'] == true ||
          (intOf(m['membershipLevel']) ?? 0) > 0,
      membershipExpiresAt: m['membershipExpiresAt']?.toString(),
      membershipSelectedGroups: ((m['membershipSelectedGroups'] as List?) ?? const [])
          .map((e) => '$e')
          .toList(growable: false),
      dailyFreeLimit: intOf(m['dailyFreeLimit']) ?? 0,
      dailyFreeUsed: intOf(m['dailyFreeUsed']) ?? 0,
      dailyFreeRemaining: intOf(m['dailyFreeRemaining']) ?? 0,
      membershipCheckinBonus: intOf(m['membershipBonus']) ?? 0,
      interpretCount: intOf(m['interpretCount']) ?? 0,
      interpretLevel: (intOf(m['interpretLevel']) ?? 1).clamp(1, 10).toInt(),
      interpretLevelName: '${m['interpretLevelName'] ?? '初识'}',
      interpretNextLevel: _levelInt(m, 'nextLevel'),
      interpretNextName: _levelStr(m, 'nextName'),
      interpretNextThreshold: _levelInt(m, 'nextThreshold'),
      interpretRemaining: _levelInt(m, 'remaining') ?? 0,
      interpretLevelOverride: intOf(m['interpretLevelOverride'] ?? _levelInfo(m)['overrideLevel']),
      levelQuickLimit: _modeInt(m, 'quick', 'limit', 0),
      levelQuickUsed: _modeInt(m, 'quick', 'used', 0),
      levelQuickRemaining: _modeInt(m, 'quick', 'remaining', 0),
      levelFullLimit: _modeInt(m, 'full', 'limit', 0),
      levelFullUsed: _modeInt(m, 'full', 'used', 0),
      levelFullRemaining: _modeInt(m, 'full', 'remaining', 0),
      levelExclusiveLimit: _modeInt(m, 'exclusive', 'limit', 0),
      levelExclusiveUsed: _modeInt(m, 'exclusive', 'used', 0),
      levelExclusiveRemaining: _modeInt(m, 'exclusive', 'remaining', 0),
    );
  }

  static int _modeInt(Map<String, dynamic> m, String mode, String field, int fallback) {
    final lf = _m(m['interpretLevelFree']);
    final modes = _m(lf['modes']);
    final item = _m(modes[mode]);
    final v = intOf(item[field]);
    if (v != null) return v;
    final topKey = 'level${mode[0].toUpperCase()}${mode.substring(1)}${field[0].toUpperCase()}${field.substring(1)}';
    final top = intOf(m[topKey]);
    if (top != null) return top;
    // 兼容旧服务端：至少按等级默认值展示（Lv.1=1 快速；Lv.2=2 快速；Lv.3=2 快速+1 完整）
    if (field == 'remaining') return fallback;
    return fallback;
  }
}

/// 宽容取整数：服务器有的字段是数字、有的是字符串
/// （管理员账号实测 `points` 就是字符串，直接 `as num?` 会抛
/// `type 'String' is not a subtype of type 'num?'`）。
/// 转换前先看原始类型，字符串再 parse。
int? intOf(dynamic v) {
  if (v is num) return v.toInt();
  if (v is String) {
    final t = v.trim();
    return int.tryParse(t) ?? double.tryParse(t)?.round();
  }
  return null;
}

/// 宽容取小数：积分余额/流水金额保留两位小数，不用 int 截断。
double? doubleOf(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}

/// 积分统一显示两位小数（如 100.00 / 8522.90）。
String fmtPoints(dynamic v) {
  final n = doubleOf(v) ?? 0;
  return n.toStringAsFixed(2);
}

/// 宽容取字符串：非字符串就 toString，不抛类型错误
String? strOf(dynamic v) {
  if (v == null) return null;
  return v is String ? v : v.toString();
}

/// 认证接口
class AuthApi {
  const AuthApi();

  /// 登录，返回 `(token, user)`
  ///
  /// 后端 DTO 对 `email` 有 `@IsEmail` 校验：传用户名时若塞进 email 字段，
  /// 会在校验层被 422 拦掉（连密码都不看）。所以含 `@` 才发 email，
  /// 否则发 username —— 这与网页端 `login()` 的处理一致。
  /// 用 refresh token 换新的 access token。
  ///
  /// access token 过期后 `/auth/me` 会返回 401，旧实现直接清登录态——
  /// 用户表现为「登录信息没了」。这里先尝试刷新，刷新成功就续上。
  Future<({String token, String? refreshToken})> refresh(String refreshToken) async {
    // 认证服务的 /auth/refresh 走 jwt-refresh 守卫：refresh token 必须放
    // Authorization: Bearer 头里（只放 body 会被 401 打回，表现为「登录状态没了」）。
    final json = await MjHttp.instance.postJson(
      AuthPaths.refresh,
      body: {'refreshToken': refreshToken, 'refresh_token': refreshToken},
      bearer: refreshToken,
    );
    final map = _unwrap(json);
    final token = (map['token'] ??
            map['accessToken'] ??
            map['access_token'] ??
            '')
        .toString();
    if (token.isEmpty) {
      throw MjApiException(401, AuthPaths.refresh, '刷新返回缺少 token');
    }
    final rt = (map['refreshToken'] ?? map['refresh_token'])?.toString();
    return (token: token, refreshToken: rt);
  }

  Future<({String token, MjUser? user, String? refreshToken})> login({
    required String email,
    required String password,
    String? token,
  }) async {
    final value = email.trim();
    final json = await MjHttp.instance.postJson(
      AuthPaths.login,
      body: value.contains('@')
          ? {'email': value, 'password': password}
          : {'username': value, 'password': password},
    );
    return _parseAuth(json);
  }

  /// 拉取服务端人机验证算术题（5 分钟有效、一次性）。
  Future<({String token, String question, int expiresIn})> fetchRegisterCaptcha() async {
    final json = await MjHttp.instance.getJson(AuthPaths.captcha);
    final map = json is Map ? Map<String, dynamic>.from(json) : const <String, dynamic>{};
    final token = (map['token'] ?? '').toString();
    final question = (map['question'] ?? '').toString();
    if (token.isEmpty || question.isEmpty) {
      throw MjApiException(502, AuthPaths.captcha, '人机验证题目返回为空');
    }
    return (
      token: token,
      question: question,
      expiresIn: intOf(map['expiresIn']) ?? 300,
    );
  }

  /// 注册（邮箱 + 密码 + 邀请码 + 人机验证；注册过程不发送邮箱验证码）。
  ///
  /// `username` 仅在显式指定时提交；省略时由服务端按邮箱前缀自动生成不重复的用户名。
  Future<({String token, MjUser? user, String? refreshToken})> register({
    required String email,
    required String password,
    required String inviteCode,
    required String captchaToken,
    required String captchaAnswer,
    String? nickname,
  }) async {
    final mail = email.trim();
    final body = <String, dynamic>{
      'email': mail,
      'password': password,
      'inviteCode': inviteCode.trim().toUpperCase(),
      'captchaToken': captchaToken.trim(),
      'captchaAnswer': captchaAnswer.trim(),
    };
    if (nickname != null && nickname.trim().isNotEmpty) {
      body['username'] = nickname.trim();
    }
    final json = await MjHttp.instance.postJson(
      AuthPaths.register,
      body: body,
    );
    return _parseAuth(json);
  }

  /// 邮箱验证码 + 新密码重置密码。
  Future<void> resetPasswordCode({
    required String email,
    required String code,
    required String password,
  }) async {
    await MjHttp.instance.postJson(
      AuthPaths.resetPasswordCode,
      body: {
        'email': email.trim(),
        'code': code.trim(),
        'password': password,
      },
    );
  }

  /// 取当前账户
  Future<MjUser?> me(String token) async {
    final json = await MjHttp.instance.getJson(AuthPaths.me, token: token);
    return MjUser.tryParse(json);
  }

  /// 取积分（服务端字段名按 rewards 返回，取 points/balance 之一）
  Future<double> points(String token) async {
    final json = await MjHttp.instance.getJson(AuthPaths.rewards, token: token);
    if (json is Map) {
      final map = Map<String, dynamic>.from(json);
      final node = map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : map;
      final v = doubleOf(node['points']) ?? doubleOf(node['balance']) ?? doubleOf(node['total']);
      if (v != null) return v;
    }
    if (json is List) {
      // 明细列表时求和
      var sum = 0.0;
      for (final e in json) {
        if (e is Map) {
          final v = doubleOf(e['points'] ?? e['amount'] ?? e['delta']);
          if (v != null) sum += v;
        }
      }
      return sum;
    }
    return 0;
  }

  /// 积分定价与规则汇总（余额、各模式单价、紫微/合盘倍率、签到与邀请奖励）。
  Future<MjRewards?> rewards(String token) async {
    final json = await MjHttp.instance.getJson(AuthPaths.rewards, token: token);
    return MjRewards.tryParse(json);
  }

  /// 发送重置邮件
  Future<void> forgot(String email) async {
    await MjHttp.instance.postJson(AuthPaths.forgot, body: {'email': email});
  }

  /// 重置密码
  Future<void> reset({required String token, required String password}) async {
    await MjHttp.instance.postJson(
      AuthPaths.reset,
      body: {'token': token, 'password': password},
    );
  }

  /// 邮箱确认
  Future<void> confirm(String token) async {
    await MjHttp.instance.postJson(
      AuthPaths.confirm,
      body: {'token': token},
    );
  }

  /// 发送/重发「邮箱验证」验证码（登录态）。返回服务端提示与是否已验证。
  ///
  /// 服务端返回：`{message, already_verified?, email?, expires_minutes?}`；
  /// 已频繁（429 `tooManyRequests`）或已验（`already_verified` 200）都不抛错，交给调用方提示。
  Future<({String message, bool alreadyVerified, String email, int? expiresMinutes})>
      sendVerifyCode({required String token, required String email}) async {
    try {
      final json = await MjHttp.instance.postJson(
        AuthPaths.resendVerify,
        token: token,
        body: {'email': email.trim()},
      );
      final map = _unwrap(json);
      final msg = (map['message'] ?? '').toString();
      return (
        message: msg.isEmpty ? '验证码已发送，请查收邮箱' : msg,
        alreadyVerified: map['already_verified'] == true || msg == 'already_verified',
        email: (map['email'] ?? email).toString(),
        expiresMinutes: intOf(map['expires_minutes']),
      );
    } on MjApiException catch (e) {
      if (e.statusCode == 429) {
        throw MjApiException(429, AuthPaths.resendVerify, '发送太频繁，请 60 秒后再试');
      }
      rethrow;
    }
  }

  /// 提交「邮箱验证」验证码（登录态）。body: `{email, code}`。
  ///
  /// 成功返回 `{message, email, emailVerified: true}`；码错/过期抛 [MjApiException]（400）。
  Future<({String message, String email})> confirmEmailCode({
    required String token,
    required String email,
    required String code,
  }) async {
    final json = await MjHttp.instance.postJson(
      AuthPaths.confirmCode,
      token: token,
      body: {'email': email.trim(), 'code': code.trim()},
    );
    final map = _unwrap(json);
    return (
      message: (map['message'] ?? '邮箱验证成功').toString(),
      email: (map['email'] ?? email).toString(),
    );
  }

  /// 每日签到。今天已签到服务器返回 409，页面据此提示。
  Future<({double amount, double balance, double checkinPoints})> checkIn(
    String token,
  ) async {
    final json = await MjHttp.instance.postJson(
      AuthPaths.checkIn,
      token: token,
    );
    final map = _unwrap(json);
    return (
      amount: doubleOf(map['amount']) ?? 0,
      balance: doubleOf(map['balance']) ?? 0,
      checkinPoints: doubleOf(map['checkinPoints']) ?? 0,
    );
  }

  /// 积分流水（最近 N 条）。
  Future<List<MjPointTx>> ledger(String token, {int limit = 12}) async {
    final json = await MjHttp.instance.getJson(
      AuthPaths.ledger,
      token: token,
      query: {'limit': '$limit'},
    );
    final list = json is List
        ? json
        : json is Map
            ? (json['items'] ?? json['data'] ?? json['ledger'] ?? const [])
            : const [];
    if (list is! List) return const [];
    return [
      for (final e in list)
        if (e is Map) MjPointTx.tryParse(Map<String, dynamic>.from(e)),
    ].whereType<MjPointTx>().toList();
  }

  /// 剥掉服务端可能套的一层 data。
  Map<String, dynamic> _unwrap(dynamic json) {
    if (json is! Map) return const {};
    final map = Map<String, dynamic>.from(json);
    final data = map['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return map;
  }

  ({String token, MjUser? user, String? refreshToken}) _parseAuth(dynamic json) {
    String token = '';
    String? refreshToken;
    MjUser? user;
    if (json is Map) {
      final map = Map<String, dynamic>.from(json);
      final data = map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : const <String, dynamic>{};
      token = (map['token'] ??
              map['accessToken'] ??
              map['access_token'] ??
              data['token'] ??
              data['accessToken'] ??
              '')
          .toString();
      refreshToken = (map['refreshToken'] ??
              map['refresh_token'] ??
              data['refreshToken'] ??
              data['refresh_token'])
          ?.toString();
      user = MjUser.tryParse(map);
    }
    if (token.isEmpty) {
      throw MjApiException(
        401,
        AuthPaths.login,
        '登录返回缺少 token 字段，请核对认证服务响应格式',
      );
    }
    return (token: token, user: user, refreshToken: refreshToken);
  }
}


/// 把认证服务返回的错误（MjApiException / 网络异常）转成好懂的中文。
String humanizeAuthError(Object e) {
  if (e is MjApiException) {
    final raw = e.body;
    // 服务端错误体：{"status":422,"errors":{"code":"invalidEmailCode"}}
    // 或 {"message":["password must be longer..."],"error":"Bad Request"}
    final codes = <String>[];
    String? message;
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        final errs = j['errors'];
        if (errs is Map) {
          for (final v in errs.values) {
            if (v != null) codes.add(v.toString());
          }
        } else if (errs is String) {
          codes.add(errs);
        }
        final m = j['message'];
        if (m is List) {
          message = m.join(' | ');
        } else if (m is String) {
          message = m;
        }
      }
    } catch (_) {
      // 非 JSON 响应按 raw 文本兜底匹配
    }
    final all = '${codes.join(' ')} $message $raw';
    String? hit;
    for (final k in const [
      'captchaRateLimited',
      'captchaRequired',
      'captchaExpired',
      'captchaInvalid',
      'registerRateLimited',
      'usernameAlreadyExists',
      'emailMismatch',
      'emailCodeTooManyAttempts',
      'emailCodeExpired',
      'invalidEmailCode',
      'codeRateLimited',
      'emailAlreadyExists',
      'invalidInviteCode',
      'accountBanned',
      'emailNotConfirmed',
      'emailNotExists',
      'incorrectEmailOrPassword',
      'incorrectPassword',
    ]) {
      if (all.contains(k)) {
        hit = k;
        break;
      }
    }
    if (hit == null && all.contains('code format is invalid')) hit = 'invalidEmailCode';
    if (hit == null && all.contains('inviteCode format is invalid')) hit = 'invalidInviteCode';
    switch (hit) {
      case 'captchaRateLimited':
        return '题目刷新太频繁，请稍等几秒再换一题';
      case 'captchaRequired':
        return '请先完成人机验证（填写算式答案）';
      case 'captchaExpired':
        return '人机验证题目已过期，请点击「换一题」后重新作答';
      case 'captchaInvalid':
        return '人机验证答案不正确，请核对算式或点「换一题」';
      case 'registerRateLimited':
        return '注册尝试太频繁，请 10 分钟后再试';
      case 'usernameAlreadyExists':
        return '该用户名已被占用，请换一个用户名';
      case 'emailMismatch':
        return '只能验证当前登录账号本人的邮箱';
      case 'emailCodeTooManyAttempts':
        return '验证码错误次数过多，请重新获取验证码';
      case 'emailCodeExpired':
        return '验证码已过期，请重新获取';
      case 'invalidEmailCode':
        return '验证码不正确，请核对 6 位数字';
      case 'codeRateLimited':
        return '发送太频繁，请稍后再试';
      case 'emailAlreadyExists':
        return '该邮箱已注册，请直接登录或找回密码';
      case 'invalidInviteCode':
        return '邀请码无效或已停用，请向好友索取新的邀请码';
      case 'accountBanned':
        return '账号已被停用，请联系管理员';
      case 'emailNotConfirmed':
        return '邮箱尚未验证，请先完成邮箱验证';
      case 'emailNotExists':
        return '该邮箱尚未注册，请确认邮箱或先注册';
      case 'incorrectEmailOrPassword':
      case 'incorrectPassword':
        return '邮箱或密码不正确';
    }
    if (all.contains('password must be longer') ||
        all.contains('password must be longer than or equal to 8')) {
      return '密码至少 8 位';
    }
    if (all.contains('must be an email')) return '邮箱格式不正确';
    if (e.statusCode == 401) return '邮箱或密码不正确';
    if (e.statusCode == 404) return '该邮箱尚未注册';
    if (e.statusCode == 429) return '操作过于频繁，请稍后再试';
    if (e.statusCode >= 500) return '服务器开小差了，请稍后重试';
    if (e.statusCode == 422 || e.statusCode == 400) return '填写的信息有误，请检查后重试';
    return '操作失败，请稍后再试（${e.statusCode}）';
  }
  final raw = e.toString();
  if (raw.contains('SocketException') ||
      raw.contains('HttpException') ||
      raw.contains('HandshakeException') ||
      raw.contains('TimeoutException') ||
      raw.contains('Connection')) {
    return '网络不可用，请检查网络后重试';
  }
  return '操作失败，请稍后再试';
}
