/// 墨荆会员中心（v2.7.4）
///
///   GET  /api/membership/plans          套餐、会员摘要与可选模型群组
///   POST /api/membership/order          { level, payType } 创建会员订单
///   GET  /api/purchase/status           轮询支付结果
///   POST /api/membership/select-groups  { groups } VIP自选 1-3 个付费群组
///
/// 支付沿用系统默认浏览器打开服务端收银台，应用内零 WebView。
library;

import 'dart:async';

import '../ui_kit.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/tokens.dart';
import '../remote/api_client.dart';
import '../state/app_state.dart';
import '../state/l10n.dart';
import '../state/ux_copy.dart';
import '../widgets/ink_paper.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';

const Map<String, String> _kPayGroupNames = {
  'chatgpt': 'ChatGPT',
  'gemini': 'Gemini',
  'claude': 'Claude',
  'glm': '智谱 GLM',
  'qwen': '通义千问',
  'hunyuan': '腾讯混元',
  'kimi': 'Kimi',
  'mimo': '小米 MiMo',
  'minimax': 'MiniMax',
  'stepfun': '阶跃星辰',
};

class _MemberSummary {
  _MemberSummary.fromJson(Map<String, dynamic> m)
      : level = _int(m['level']),
        active = m['active'] == true || _int(m['level']) > 0,
        name = '${m['name'] ?? '免费用户'}',
        expiresAt = m['expiresAt']?.toString(),
        selectedGroups = ((m['selectedGroups'] as List?) ?? const [])
            .map((e) => '$e')
            .toList(growable: false),
        freeLimit = _int(m['dailyFreeLimit']),
        freeUsed = _int(m['dailyFreeUsed']),
        freeRemaining = _int(m['dailyFreeRemaining']),
        checkinBonus = _int(m['checkinBonus']),
        interpretCount = _int(m['interpretCount']),
        interpretLevel = _int(m['interpretLevel']) < 1 ? 1 : _int(m['interpretLevel']),
        interpretLevelName = '${m['interpretLevelName'] ?? '初识'}',
        interpretNextLevel = _infoInt(m, 'nextLevel'),
        interpretNextName = _infoStr(m, 'nextName'),
        interpretNextThreshold = _infoInt(m, 'nextThreshold'),
        interpretRemaining = _infoInt(m, 'remaining') ?? 0,
        interpretProgress = _infoDouble(m, 'progress'),
        interpretLevelOverride = _int(m['interpretLevelOverride']),
        levelQuickLimit = _int(m['levelQuickLimit']),
        levelQuickRemaining = _int(m['levelQuickRemaining']),
        levelFullLimit = _int(m['levelFullLimit']),
        levelFullRemaining = _int(m['levelFullRemaining']),
        levelExclusiveLimit = _int(m['levelExclusiveLimit']),
        levelExclusiveRemaining = _int(m['levelExclusiveRemaining']);

  final int level;
  final bool active;
  final String name;
  final String? expiresAt;
  final List<String> selectedGroups;
  final int freeLimit, freeUsed, freeRemaining, checkinBonus;
  final int interpretCount, interpretLevel, interpretRemaining;
  final String interpretLevelName;
  final int? interpretNextLevel, interpretNextThreshold;
  final String? interpretNextName;
  final double? interpretProgress;
  final int interpretLevelOverride;
  final int levelQuickLimit, levelQuickRemaining;
  final int levelFullLimit, levelFullRemaining;
  final int levelExclusiveLimit, levelExclusiveRemaining;

  static Map<String, dynamic> _info(Map<String, dynamic> m) {
    final raw = m['interpretLevelInfo'];
    return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  }

  static int? _infoInt(Map<String, dynamic> m, String key) {
    final v = _info(m)[key] ?? m[key];
    if (v == null) return null;
    if (v is num) return v.toInt();
    return int.tryParse('$v');
  }

  static String? _infoStr(Map<String, dynamic> m, String key) {
    final v = _info(m)[key] ?? m[key];
    return v == null ? null : '$v';
  }

  static double? _infoDouble(Map<String, dynamic> m, String key) {
    final v = _info(m)[key] ?? m[key];
    if (v is num) return v.toDouble();
    return double.tryParse('$v');
  }

  static int _int(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  String get expiryLabel {
    final raw = expiresAt;
    if (raw == null || raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }
}

class _MemberPeriod {
  _MemberPeriod.fromJson(Map<String, dynamic> m)
      : id = '${m['id'] ?? 'month'}',
        name = '${m['name'] ?? '月卡'}',
        months = _MemberSummary._int(m['months']),
        days = _MemberSummary._int(m['days']),
        price = '${m['price'] ?? ''}',
        originalPrice = '${m['originalPrice'] ?? ''}',
        discountLabel = '${m['discountLabel'] ?? ''}',
        firstMonthEligible = m['firstMonthEligible'] == true,
        firstTag = '${m['firstTag'] ?? ''}',
        priceLabel = '${m['priceLabel'] ?? ''}';

  final String id, name, price, originalPrice, discountLabel, firstTag, priceLabel;
  final int months, days;
  final bool firstMonthEligible;
}

class _MemberPlan {
  _MemberPlan.fromJson(Map<String, dynamic> m)
      : level = _MemberSummary._int(m['level']),
        name = '${m['name'] ?? ''}',
        subtitle = '${m['subtitle'] ?? ''}',
        badge = '${m['badge'] ?? ''}',
        days = _MemberSummary._int(m['days']),
        price = '${m['price'] ?? ''}',
        firstPrice = '${m['firstPrice'] ?? ''}',
        renewPrice = '${m['renewPrice'] ?? ''}',
        firstTag = '${m['firstTag'] ?? '首月特惠'}',
        firstMonthEligible = m['firstMonthEligible'] == true,
        isCurrent = m['isCurrent'] == true,
        purchasable = m['purchasable'] != false,
        disabledReason = '${m['disabledReason'] ?? ''}',
        benefits = ((m['benefits'] as List?) ?? const [])
            .map((e) => '$e')
            .toList(growable: false),
        periods = ((m['periods'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => _MemberPeriod.fromJson(e.cast<String, dynamic>()))
            .toList(growable: false);

  final int level;
  final String name, subtitle, badge, price, firstPrice, renewPrice, firstTag;
  final int days;
  final bool firstMonthEligible, isCurrent, purchasable;
  final String disabledReason;
  final List<String> benefits;
  final List<_MemberPeriod> periods;

  List<_MemberPeriod> get safePeriods => periods.isNotEmpty
      ? periods
      : [
          _MemberPeriod.fromJson({
            'id': 'month',
            'name': '月卡',
            'months': 1,
            'days': days > 0 ? days : 30,
            'price': price,
            'originalPrice': renewPrice,
            'discountLabel': '',
            'firstMonthEligible': firstMonthEligible,
            'firstTag': firstTag,
          }),
        ];
}

class _MemberGroup {
  _MemberGroup.fromJson(Map<String, dynamic> m)
      : id = '${m['id'] ?? ''}',
        name = '${m['name'] ?? ''}',
        free = m['free'] == true,
        vip1Selectable = m['vip1Selectable'] == true,
        vip2Unlocked = m['vip2Unlocked'] == true;

  final String id, name;
  final bool free, vip1Selectable, vip2Unlocked;
}

class _MemberOrder {
  _MemberOrder.fromJson(Map<String, dynamic> m)
      : outTradeNo = '${m['outTradeNo'] ?? ''}',
        payUrl = '${m['payUrl'] ?? ''}',
        money = '${m['money'] ?? ''}',
        level = _MemberSummary._int(m['membershipLevel']);

  final String outTradeNo, payUrl, money;
  final int level;
}

class MembershipPage extends StatefulWidget {
  const MembershipPage({super.key});

  @override
  State<MembershipPage> createState() => _MembershipPageState();
}

class _MembershipPageState extends State<MembershipPage>
    with WidgetsBindingObserver {
  bool _loading = true;
  String? _error;
  String? _notice;
  _MemberSummary? _summary;
  List<_MemberPlan> _plans = const [];
  List<_MemberGroup> _groups = const [];
  int _selectedLevel = 1;
  String _selectedPeriod = 'month';
  String _payType = 'alipay';
  bool _submitting = false;
  bool _paid = false;
  _MemberOrder? _order;
  Timer? _poll;
  int _pollCount = 0;
  final Set<String> _pickedGroups = <String>{};
  bool _savingGroups = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  String? get _token => AppScope.maybeRead(context)?.token;

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await MjHttp.instance.getJson(
        '/api/membership/plans',
        token: _token,
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      final plans = ((map['plans'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => _MemberPlan.fromJson(e.cast<String, dynamic>()))
          .toList();
      final groups = ((map['groups'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => _MemberGroup.fromJson(e.cast<String, dynamic>()))
          .toList();
      final summary = map['membership'] is Map
          ? _MemberSummary.fromJson(
              (map['membership'] as Map).cast<String, dynamic>())
          : null;
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _groups = groups;
        _summary = summary;
        _loading = false;
        if (_pickedGroups.isEmpty && summary != null) {
          _pickedGroups.addAll(summary.selectedGroups
              .where((g) => _kPayGroupNames.containsKey(g)));
        }
        final picked = plans.where((p) => p.level == _selectedLevel);
        if (picked.isEmpty && plans.isNotEmpty) {
          _selectedLevel = plans.first.level;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _humanize(e);
      });
    }
  }

  _MemberPlan? get _plan {
    for (final p in _plans) {
      if (p.level == _selectedLevel) return p;
    }
    return _plans.isEmpty ? null : _plans.first;
  }

  _MemberPeriod _periodOf(_MemberPlan p) {
    final ps = p.safePeriods;
    for (final x in ps) {
      if (x.id == _selectedPeriod) return x;
    }
    return ps.first;
  }

  String _periodLabel(String id) {
    switch (id) {
      case 'quarter':
        return L10n.t('季卡 · 3 个月', 'Quarter · 3 months');
      case 'year':
        return L10n.t('年卡 · 12 个月', 'Year · 12 months');
      default:
        return L10n.t('月卡 · 1 个月', 'Monthly · 1 month');
    }
  }

  String _humanize(Object e) {
    if (e is MjApiException) {
      try {
        final m = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(e.body);
        if (m != null) return m.group(1)!;
      } catch (_) {}
      if (e.needsAuth) {
        return L10n.t('请先登录后再开通会员。', 'Please sign in first.');
      }
      if (e.statusCode == 503) {
        return L10n.t('支付服务暂时不可用，请稍后再试。',
            'Payment is temporarily unavailable.');
      }
    }
    return MjUxCopy.friendlyError(
      e,
      fallback: L10n.t('网络不太稳定，请检查网络后重试。',
          'Network is unstable. Please try again.'),
    );
  }

  Future<void> _submit() async {
    final state = AppScope.maybeRead(context);
    if (state == null) return;
    if (state.token == null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AuthPage()),
      );
      await _load();
      return;
    }
    final plan = _plan;
    if (plan == null || _submitting || !plan.purchasable) return;
    final period = _periodOf(plan);
    final payName = _payType == 'wxpay'
        ? L10n.t('微信支付', 'WeChat Pay')
        : L10n.t('支付宝', 'Alipay');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.inkRaised,
        title: Text(
          L10n.t('确认开通${plan.name}', 'Confirm ${plan.name}'),
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 17,
            color: MjColors.textPrimary,
          ),
        ),
        content: Text(
          L10n.t(
            '即将开通「${plan.name} · ${period.name}」，有效期 ${period.days} 天，支付金额 ¥${period.price}，支付方式：$payName。\n\n'
                '支付成功后会员权益自动生效；到期后自动收回，不会自动续费。',
            'Activate ${plan.name} · ${period.name} for ¥${period.price} (${period.days} days) via $payName?\n\n'
                'Benefits start automatically after payment and expire at the end of the period.',
          ),
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            height: 1.6,
            color: MjColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(L10n.t('再想想', 'Cancel'),
                style: TextStyle(color: MjColors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              L10n.t('确认支付', 'Pay'),
              style: TextStyle(
                color: MjColors.goldBright,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
      _notice = null;
      _paid = false;
    });
    try {
      final res = await MjHttp.instance.postJson(
        '/api/membership/order',
        token: state.token,
        body: {
          'level': plan.level,
          'period': period.id,
          'payType': _payType,
        },
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      final order = _MemberOrder.fromJson(map);
      if (!mounted) return;
      setState(() {
        _order = order;
        _submitting = false;
      });
      _startPoll();
      await _openInBrowser();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = _humanize(e);
      });
    }
  }

  void _startPoll() {
    _poll?.cancel();
    _pollCount = 0;
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _checkStatus());
  }

  Future<void> _checkStatus() async {
    final order = _order;
    if (order == null || _paid || !mounted) return;
    _pollCount++;
    if (_pollCount > 200) {
      _poll?.cancel();
      return;
    }
    try {
      final res = await MjHttp.instance.getJson(
        '/api/purchase/status',
        token: _token,
        query: {'outTradeNo': order.outTradeNo},
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      if (map['status'] == 'paid' && !_paid && mounted) {
        _poll?.cancel();
        setState(() {
          _paid = true;
          _notice = order.level == 1
              ? L10n.t('支付成功！VIP已生效，请在下方任选 3 个模型群组。',
                  'Payment received. Pick up to 3 model groups below.')
              : L10n.t('支付成功！SVIP已生效，全部模型已解锁。',
                  'Payment received. All models are unlocked.');
        });
        final state = AppScope.maybeRead(context);
        try {
          await state?.refreshUser();
        } catch (_) {}
        await _load();
      }
    } catch (_) {
      // 轮询失败静默重试
    }
  }

  Future<void> _openInBrowser() async {
    final order = _order;
    if (order == null) return;
    try {
      final ok = await launchUrl(
        Uri.parse(order.payUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        setState(() => _error = L10n.t(
          '未能唤起系统浏览器，请确认设备已安装浏览器后点「刷新状态」。',
          'Could not open the browser. Tap refresh status after paying.',
        ));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = L10n.t(
          '未能唤起系统浏览器，请确认设备已安装浏览器后点「刷新状态」。',
          'Could not open the browser. Tap refresh status after paying.',
        ));
      }
    }
  }

  Future<void> _saveGroups() async {
    final state = AppScope.maybeRead(context);
    if (state == null || state.token == null || _savingGroups) return;
    if (_pickedGroups.length != 3) {
      setState(() => _error =
          L10n.t('请选择 3 个模型群组。', 'Please choose exactly 3 model groups.'));
      return;
    }
    setState(() {
      _savingGroups = true;
      _error = null;
    });
    try {
      await MjHttp.instance.postJson(
        '/api/membership/select-groups',
        token: state.token,
        body: {'groups': _pickedGroups.toList()},
      );
      if (!mounted) return;
      setState(() {
        _savingGroups = false;
        _notice = L10n.t('已保存！选中的模型群组已解锁。',
            'Saved. Selected model groups are unlocked.');
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _savingGroups = false;
        _error = _humanize(e);
      });
    }
  }

  String _fmtPrice(String v) => double.tryParse(v)?.toStringAsFixed(2) ?? v;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final summary = _summary;
    final plan = _plan;
    final loggedIn = state.token != null;
    return MjPageShell(
      title: L10n.t('墨荆会员', 'Mojing Membership'),
      subtitle: L10n.t('会员权益 · 模型解锁 · 每日免费解读', 'Benefits · Models · Daily reads'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSummaryCard(summary, loggedIn),
          const SizedBox(height: MjGrid.s3),
          _buildInterpretLevelCard(summary),
          const SizedBox(height: MjGrid.s4),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: MjGrid.s3),
              child: Text(
                _error!,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.error,
                ),
              ),
            ),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: MjGrid.s3),
              child: Text(
                _notice!,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.goldBright,
                ),
              ),
            ),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s10),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: MjColors.goldLine,
                ),
              ),
            )
          else ...[
            Text(
              L10n.t('选择会员等级', 'Choose a plan'),
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 17,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            _buildPeriodPicker(),
            for (final p in _plans) ...[
              _buildPlanCard(p),
              const SizedBox(height: MjGrid.s3),
            ],
            if (summary != null && summary.level == 1)
              _buildVip1GroupPicker(summary),
            if (summary != null && summary.level == 2) _buildVip2Note(),
            if (plan != null) _buildPayMethods(),
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              key: const ValueKey('membership-buy-button'),
              label: _buttonLabel(plan, loggedIn),
              expand: true,
              onPressed: (_submitting || plan == null || !plan.purchasable)
                  ? null
                  : _submit,
            ),
            if (_order != null && !_paid) ...[
              const SizedBox(height: MjGrid.s2),
              Center(
                child: TextButton(
                  onPressed: _checkStatus,
                  child: Text(
                    L10n.t('我已支付，刷新状态', 'I have paid · Refresh status'),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.goldBright,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: MjGrid.s3),
            Text(
              L10n.t(
                '说明：会员到期后权益自动收回，不会自动续费。VIP 首月 9.9 元、原价 128 元/月；SVIP 首月 19.9 元、原价 288 元/月；'
                    '季卡按原价 5 折，年卡按原价 6 折，首月特惠仅适用于月卡。每日免费解读额度当日有效，不累计到次日。',
                'Membership expires automatically and does not renew by itself. '
                    'Renewals are billed at the regular monthly price. Daily free reads reset each day.',
              ),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInterpretLevelCard(_MemberSummary? s) {
    final lv = s?.interpretLevel ?? 1;
    final name = s?.interpretLevelName ?? '初识';
    final count = s?.interpretCount ?? 0;
    final nextLv = s?.interpretNextLevel;
    final nextName = s?.interpretNextName;
    final nextAt = s?.interpretNextThreshold;
    final remaining = s?.interpretRemaining ?? 0;
    final progress = s?.interpretProgress ?? 0.0;
    final overrideOn = (s?.interpretLevelOverride ?? 0) > 0;
    final quotaParts = <String>[
      if ((s?.levelQuickLimit ?? 0) > 0)
        L10n.t('快速 ${s?.levelQuickRemaining ?? 0}/${s?.levelQuickLimit ?? 0} 次', 'Quick ${s?.levelQuickRemaining ?? 0}/${s?.levelQuickLimit ?? 0}'),
      if ((s?.levelFullLimit ?? 0) > 0)
        L10n.t('完整 ${s?.levelFullRemaining ?? 0}/${s?.levelFullLimit ?? 0} 次', 'Full ${s?.levelFullRemaining ?? 0}/${s?.levelFullLimit ?? 0}'),
      if ((s?.levelExclusiveLimit ?? 0) > 0)
        L10n.t('深度 ${s?.levelExclusiveRemaining ?? 0}/${s?.levelExclusiveLimit ?? 0} 次', 'Deep ${s?.levelExclusiveRemaining ?? 0}/${s?.levelExclusiveLimit ?? 0}'),
    ];
    const levels = <(int, String, int)>[
      (1, '初识', 0), (2, '启明', 3), (3, '探微', 10), (4, '通幽', 25),
      (5, '洞玄', 50), (6, '知微', 100), (7, '观澜', 200), (8, '执象', 400),
      (9, '合道', 800), (10, '墨荆宗师', 1500),
    ];
    return MjGlassCard(
      tint: MjColors.goldLine.withValues(alpha: 0.10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: MjColors.goldLine),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  L10n.t('解读等级 · Lv.$lv $name', 'Reading Level · Lv.$lv ${L10n.auto(name)}'),
                  style: TextStyle(fontFamily: MjFont.serif, fontSize: 16, color: MjColors.textPrimary),
                ),
              ),
              Text(
                L10n.t('已解读 $count 次', '$count readings'),
                style: TextStyle(fontFamily: MjFont.sans, fontSize: 11.5, color: MjColors.goldBright),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: MjColors.surfaceSubtle,
              valueColor: AlwaysStoppedAnimation<Color>(MjColors.goldBright),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            nextAt == null
                ? L10n.t('已达到最高等级 · 感谢你一路相伴', 'Maximum level reached · Thank you for reading with us')
                : L10n.t('距离 Lv.$nextLv ${L10n.auto(nextName ?? '')}（$nextAt 次）还差 $remaining 次', '${remaining} more to Lv.$nextLv ${L10n.auto(nextName ?? '')} ($nextAt readings)'),
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 11.5, color: MjColors.textSecondary, height: 1.5),
          ),
          if (overrideOn) ...[
            const SizedBox(height: 4),
            Text(
              L10n.t('当前等级由管理员调整，每日免费额度按当前等级生效。', 'Level set by admin; daily quota follows the current level.'),
              style: TextStyle(fontFamily: MjFont.sans, fontSize: 10.5, color: MjColors.goldLine),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            quotaParts.isEmpty
                ? L10n.t('今日等级免费解读额度：当前等级暂无额度', 'Today level free quota: none at this level')
                : L10n.t('今日等级免费解读额度：${quotaParts.join(' · ')}', 'Today level free quota: ${quotaParts.join(' · ')}'),
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 11.5, color: MjColors.goldLine, fontWeight: FontWeight.w500, height: 1.45),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in levels)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: item.$1 == lv ? MjColors.goldBright.withValues(alpha: 0.18) : MjColors.surfaceSubtle,
                    border: Border.all(
                      color: item.$1 == lv ? MjColors.goldBright : MjColors.goldLine.withValues(alpha: 0.20),
                    ),
                  ),
                  child: Text(
                    'Lv.${item.$1} ${L10n.auto(item.$2)} · ${item.$3}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10,
                      color: item.$1 == lv ? MjColors.goldBright : MjColors.textMuted,
                      fontWeight: item.$1 == lv ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            L10n.t('等级只看累计完成 AI 解读的次数，免费解读与会员解读都计入；每跨过一个门槛自动升级，不会降级。',
                'Your level counts every completed AI reading, free or member. It upgrades automatically at each threshold and never drops.'),
            style: TextStyle(fontFamily: MjFont.sans, fontSize: 10.5, color: MjColors.textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(_MemberSummary? summary, bool loggedIn) {
    final active = summary?.active ?? false;
    final level = summary?.level ?? 0;
    final title = active
        ? (level == 2
            ? L10n.t('SVIP', 'VIP Level 2')
            : L10n.t('VIP', 'VIP Level 1'))
        : L10n.t('免费用户', 'Free Plan');
    final expiry = summary?.expiryLabel ?? '';
    final freeRemaining = summary?.freeRemaining ?? 0;
    final freeLimit = summary?.freeLimit ?? 0;
    final checkinBonus = summary?.checkinBonus ?? 0;
    final lines = <String>[
      if (active && expiry.isNotEmpty)
        L10n.t('有效期至 $expiry', 'Valid until $expiry'),
      if (active)
        L10n.t(
          '每日免费解读剩余 $freeRemaining/$freeLimit 次',
          'Daily free reads: $freeRemaining/$freeLimit',
        ),
      if (active)
        L10n.t(
          '每日签到积分额外 +$checkinBonus',
          'Daily check-in bonus +$checkinBonus',
        ),
      if (!active)
        L10n.t(
          '当前仅可使用 DeepSeek 模型；开通会员可解锁更多模型、每日免费解读和签到积分加成。',
          'Free plan includes DeepSeek only. Upgrade for more models, free daily reads and check-in bonus.',
        ),
    ];
    return MjGlassCard(
      tint: MjColors.glowInk,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.workspace_premium_rounded,
                  size: 20, color: MjColors.goldLine),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: Text(
                  L10n.t('当前会员：$title', 'Current plan: $title'),
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 17,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  height: 1.65,
                  color: MjColors.textSecondary,
                ),
              ),
            ),
          if (!loggedIn) ...[
            const SizedBox(height: MjGrid.s2),
            Text(
              L10n.t('登录后可查看自己的会员状态并开通。',
                  'Sign in to check your membership and subscribe.'),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPeriodPicker() {
    const ids = ['month', 'quarter', 'year'];
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            L10n.t('选择会员时长', 'Choose a billing period'),
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 15,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < ids.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    key: ValueKey('membership-period-${ids[i]}'),
                    onTap: () => setState(() => _selectedPeriod = ids[i]),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        color: _selectedPeriod == ids[i]
                            ? MjColors.goldBright.withValues(alpha: 0.16)
                            : MjColors.surfaceSubtle,
                        border: Border.all(
                          color: _selectedPeriod == ids[i]
                              ? MjColors.goldBright
                              : MjColors.goldLine.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        ids[i] == 'month'
                            ? L10n.t('月卡', '1 Month')
                            : ids[i] == 'quarter'
                                ? L10n.t('季卡 5 折', '3 Months · 50%')
                                : L10n.t('年卡 6 折', '1 Year · 60%'),
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          fontWeight: _selectedPeriod == ids[i] ? FontWeight.w600 : FontWeight.w400,
                          color: _selectedPeriod == ids[i]
                              ? MjColors.goldBright
                              : MjColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            L10n.t(
              '提示：季卡按原价 5 折，年卡按原价 6 折；首月特惠仅适用于月卡。',
              'Quarter is 50% of the monthly rate; yearly is 60%. First-month promo applies to monthly only.',
            ),
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(_MemberPlan p) {
    final selected = _selectedLevel == p.level;
    final period = _periodOf(p);
    final price = _fmtPrice(period.price);
    final renew = _fmtPrice(p.renewPrice);
    final first = _fmtPrice(p.firstPrice);
    final original = _fmtPrice(period.originalPrice);
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      tint: selected ? MjColors.goldLine.withValues(alpha: 0.12) : null,
      onTap: p.purchasable
          ? () => setState(() => _selectedLevel = p.level)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  p.badge,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.name,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 17,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              if (p.isCurrent)
                Text(
                  L10n.t('当前等级', 'Current'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.goldBright,
                  ),
                ),
            ],
          ),
          if (p.subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              p.subtitle,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
          const SizedBox(height: MjGrid.s3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '¥$price',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 26,
                  height: 1.1,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  L10n.t('/ ${period.days} 天', '/ ${period.days} days'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
              const Spacer(),
              if (period.id != 'month' && period.discountLabel.isNotEmpty)
                Text(
                  L10n.t('${period.discountLabel} · 原价 ¥$original', '${period.discountLabel} · Reg. ¥$original'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.goldBright,
                  ),
                )
              else if (period.firstMonthEligible)
                Text(
                  L10n.t('${period.firstTag} · 原价 ¥$renew', '${period.firstTag} · Reg. ¥$renew'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.goldBright,
                  ),
                )
              else
                Text(
                  L10n.t('续费价 ¥$renew/月', 'Renewal ¥$renew / mo'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.textMuted,
                  ),
                ),
            ],
          ),
          if (period.id == 'month' && period.firstMonthEligible)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                L10n.t('首月 ¥$first，之后恢复原价 ¥$renew/月',
                    'First month ¥$first, then ¥$renew/month'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textSecondary,
                ),
              ),
            )
          else if (period.id != 'month')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                L10n.t('${period.name} ¥$price，折合 ¥${((double.tryParse(period.price) ?? 0) / (period.months <= 0 ? 1 : period.months)).toStringAsFixed(2)}/月',
                    '${period.name} ¥$price, about ¥${((double.tryParse(period.price) ?? 0) / (period.months <= 0 ? 1 : period.months)).toStringAsFixed(2)}/month'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: MjGrid.s3),
          for (final b in p.benefits)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_rounded, size: 14, color: MjColors.goldBright),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      b,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        height: 1.55,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!p.purchasable && p.disabledReason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                p.disabledReason,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVip1GroupPicker(_MemberSummary summary) {
    final selectable =
        _groups.where((g) => g.vip1Selectable).toList(growable: false);
    final locked = summary.selectedGroups.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: MjPaperCard(
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.t('VIP：任选 3 个模型群组', 'VIP Level 1 · Pick 3 model groups'),
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              locked
                  ? L10n.t(
                      '已选定 ${_pickedGroups.length}/3 个模型群组；选择后以后不能更改，会员到期自动收回。',
                      'Selected ${_pickedGroups.length}/3 model groups. This choice is final and expires with membership.',
                    )
                  : L10n.t(
                      '已选 ${_pickedGroups.length}/3（不含免费的 DeepSeek）。选择后以后不能更改，请谨慎选择。',
                      'Selected ${_pickedGroups.length}/3 (DeepSeek is always free). This choice cannot be changed later.',
                    ),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.6,
                color: MjColors.textMuted,
              ),
            ),
            const SizedBox(height: MjGrid.s3),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in selectable)
                  MjInkCapsule(
                    label: _kPayGroupNames[g.id] ?? g.name,
                    active: _pickedGroups.contains(g.id),
                    onTap: locked
                        ? null
                        : () {
                            setState(() {
                              if (_pickedGroups.contains(g.id)) {
                                _pickedGroups.remove(g.id);
                              } else if (_pickedGroups.length < 3) {
                                _pickedGroups.add(g.id);
                              } else {
                                _error = L10n.t('最多选择 3 个模型群组。',
                                    'You can choose up to 3 groups.');
                              }
                            });
                          },
                  ),
              ],
            ),
            const SizedBox(height: MjGrid.s3),
            if (!locked)
              MjPillButton(
                key: const ValueKey('membership-save-groups'),
                label: _savingGroups
                    ? L10n.t('保存中…', 'Saving...')
                    : L10n.t('确认选择（以后不可更改）', 'Confirm (cannot be changed)'),
                expand: true,
                onPressed: _savingGroups ? null : _saveGroups,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVip2Note() {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: MjPaperCard(
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Text(
          L10n.t(
            'SVIP已解锁全部模型群组（含 DeepSeek 与全部付费群组），无需自选，到期后自动恢复免费权益。',
            'VIP Level 2 unlocks all model groups automatically until membership expires.',
          ),
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            height: 1.65,
            color: MjColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildPayMethods() {
    Widget chip(String id, String zh, String en) {
      final active = _payType == id;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _payType = id),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.pill),
              color: active
                  ? MjColors.goldBright.withValues(alpha: 0.16)
                  : null,
              border: Border.all(
                color: active
                    ? MjColors.goldBright
                    : MjColors.goldLine.withValues(alpha: 0.28),
              ),
            ),
            child: Text(
              L10n.t(zh, en),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                color: active ? MjColors.goldBright : MjColors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s2),
      child: Row(
        children: [
          chip('alipay', '支付宝', 'Alipay'),
          const SizedBox(width: MjGrid.s3),
          chip('wxpay', '微信支付', 'WeChat Pay'),
        ],
      ),
    );
  }

  String _buttonLabel(_MemberPlan? plan, bool loggedIn) {
    if (!loggedIn) return L10n.t('登录后开通', 'Sign in to subscribe');
    if (_submitting) return L10n.t('正在创建订单…', 'Creating order...');
    if (_paid) return L10n.t('已开通', 'Activated');
    if (plan == null) return L10n.t('暂无可购买套餐', 'No plans available');
    if (!plan.purchasable) {
      return plan.disabledReason.isNotEmpty
          ? plan.disabledReason
          : L10n.t('当前等级更高，无需购买', 'Higher plan is active');
    }
    final period = _periodOf(plan);
    final price = _fmtPrice(period.price);
    if (plan.isCurrent) {
      return L10n.t('续费 ${period.name} ¥$price', 'Renew ${period.name} · ¥$price');
    }
    return L10n.t(
      '${period.id == 'month' && period.firstMonthEligible ? '首月开通' : '立即开通'} ${period.name} ¥$price',
      '${period.id == 'month' && period.firstMonthEligible ? 'Start now' : 'Subscribe'} · ${period.name} ¥$price',
    );
  }
}
