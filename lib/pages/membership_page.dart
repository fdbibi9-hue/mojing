/// 墨荆会员中心（v2.7.4）
///
///   GET  /api/membership/plans          套餐、会员摘要与可选模型群组
///   POST /api/membership/order          { level, payType } 创建会员订单
///   GET  /api/purchase/status           轮询支付结果
///   POST /api/membership/select-groups  { groups } 一级会员自选 1-3 个付费群组
///
/// 支付沿用系统默认浏览器打开服务端收银台，应用内零 WebView。
library;

import 'dart:async';

import 'package:flutter/material.dart';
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
        checkinBonus = _int(m['checkinBonus']);

  final int level;
  final bool active;
  final String name;
  final String? expiresAt;
  final List<String> selectedGroups;
  final int freeLimit, freeUsed, freeRemaining, checkinBonus;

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
            .toList(growable: false);

  final int level;
  final String name, subtitle, badge, price, firstPrice, renewPrice, firstTag;
  final int days;
  final bool firstMonthEligible, isCurrent, purchasable;
  final String disabledReason;
  final List<String> benefits;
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
            '即将开通「${plan.name}」，支付金额 ¥${plan.price}，支付方式：$payName。\n\n'
                '支付成功后会员权益自动生效；到期后自动收回，不会自动续费。',
            'Activate ${plan.name} for ¥${plan.price} via $payName?\n\n'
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
        body: {'level': plan.level, 'payType': _payType},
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
              ? L10n.t('支付成功！一级会员已生效，请在下方任选 3 个模型群组。',
                  'Payment received. Pick up to 3 model groups below.')
              : L10n.t('支付成功！二级会员已生效，全部模型已解锁。',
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
    if (_pickedGroups.isEmpty || _pickedGroups.length > 3) {
      setState(() => _error =
          L10n.t('请选择 1-3 个模型群组。', 'Please choose 1-3 model groups.'));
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
                '说明：会员到期后权益自动收回，不会自动续费。一级会员首次开通后，续费按原价 59 元/月；'
                    '二级会员首次开通后，续费按原价 128 元/月。每日免费解读额度当日有效，不累计到次日。',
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

  Widget _buildSummaryCard(_MemberSummary? summary, bool loggedIn) {
    final active = summary?.active ?? false;
    final level = summary?.level ?? 0;
    final title = active
        ? (level == 2
            ? L10n.t('二级会员', 'VIP Level 2')
            : L10n.t('一级会员', 'VIP Level 1'))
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

  Widget _buildPlanCard(_MemberPlan p) {
    final selected = _selectedLevel == p.level;
    final price = _fmtPrice(p.price);
    final renew = _fmtPrice(p.renewPrice);
    final first = _fmtPrice(p.firstPrice);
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
                  L10n.t('/ ${p.days} 天', '/ ${p.days} days'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.textMuted,
                  ),
                ),
              ),
              const Spacer(),
              if (p.firstMonthEligible)
                Text(
                  L10n.t('${p.firstTag} · 原价 ¥$renew', '${p.firstTag} · Reg. ¥$renew'),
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
          if (p.firstMonthEligible)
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
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s3),
      child: MjPaperCard(
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.t('一级会员：任选 3 个模型群组', 'VIP Level 1 · Pick 3 model groups'),
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 16,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              L10n.t(
                '已选 ${_pickedGroups.length}/3（不含免费的 DeepSeek）。保存后立即解锁，会员到期自动收回。',
                'Selected ${_pickedGroups.length}/3 (DeepSeek is always free). Saved groups unlock now and expire with membership.',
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
                    onTap: () {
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
            MjPillButton(
              key: const ValueKey('membership-save-groups'),
              label: _savingGroups
                  ? L10n.t('保存中…', 'Saving...')
                  : L10n.t('保存所选模型', 'Save selected groups'),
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
            '二级会员已解锁全部模型群组（含 DeepSeek 与全部付费群组），无需自选，到期后自动恢复免费权益。',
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
    if (plan.isCurrent) {
      return L10n.t('续费 ¥${_fmtPrice(plan.price)}', 'Renew ¥${_fmtPrice(plan.price)}');
    }
    return L10n.t(
      '${plan.firstMonthEligible ? '首月开通' : '立即开通'} ¥${_fmtPrice(plan.price)}',
      '${plan.firstMonthEligible ? 'Start now' : 'Subscribe'} ¥${_fmtPrice(plan.price)}',
    );
  }
}
