/// 积分充值 —— 纯原生内购页（v1.7.6 起 · 全应用零 WebView）。
///
/// 页面与下单全部是 Flutter 原生 + 自家服务器接口：
///   GET  /api/purchase/packages  套餐与支付方式
///   POST /api/purchase/order     服务端直连 MPAY 创建订单，返回收银台地址
///   GET  /api/purchase/status    轮询订单；服务端确认已付后自动入账
/// 支付时用系统默认浏览器 / 支付 App 打开服务端返回的收银台地址（应用内零 WebView）；
/// 支付完成后回到本页（或点「刷新状态」），订单自动核对并到账。
library;

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/tokens.dart';
import '../remote/api_client.dart';
import '../remote/auth_api.dart' show MjRewards, fmtPoints;
import '../state/app_state.dart';
import '../state/ux_copy.dart';
import '../widgets/ink_paper.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';

/// 按当前积分规则，估算一套餐大约能做几次快速 / 完整解读。
String packageUsageSummary(
  int points, {
  double? quickCost,
  double? fullCost,
}) {
  final quick = (quickCost ?? 300).round();
  final full = (fullCost ?? 900).round();
  final quickTimes = quick <= 0 ? 0 : points ~/ quick;
  final fullTimes = full <= 0 ? 0 : points ~/ full;
  if (fullTimes < 1) {
    return '约可做 $quickTimes 次快速解读';
  }
  return '约可做 $quickTimes 次快速解读，或 $fullTimes 次完整解读';
}

T? _firstWhereOrNull<T>(List<T> list, bool Function(T) test) {
  for (final e in list) {
    if (test(e)) return e;
  }
  return null;
}

class _Pkg {
  _Pkg.fromJson(Map<String, dynamic> m)
      : id = '${m['id']}',
        points = (m['points'] as num?)?.toInt() ?? 0,
        price = '${m['price']}',
        original = '${m['original'] ?? m['price']}',
        tag = '${m['tag'] ?? ''}',
        title = '${m['title'] ?? ''}',
        desc = '${m['desc'] ?? ''}',
        badge = m['badge']?.toString(),
        soldOut = m['soldOut'] == true;

  final String id;
  final int points;
  final String price;
  final String original;
  final String tag;
  final String title;
  final String desc;
  final String? badge;
  final bool soldOut;

  int get cents {
    final v = double.tryParse(price) ?? 0;
    return (v * 100).round();
  }
}

class _OrderResp {
  _OrderResp.fromJson(Map<String, dynamic> m)
      : outTradeNo = '${m['outTradeNo']}',
        payUrl = '${m['payUrl']}',
        points = (m['points'] as num?)?.toInt() ?? 0,
        money = '${m['money']}';
  final String outTradeNo;
  final String payUrl;
  final int points;
  final String money;
}

class PurchasePage extends StatefulWidget {
  const PurchasePage({super.key, this.entryUrl});

  /// 兼容旧调用方；原生内购不再使用
  final String? entryUrl;

  @override
  State<PurchasePage> createState() => _PurchasePageState();
}

class _PurchasePageState extends State<PurchasePage> with WidgetsBindingObserver {
  bool _loading = true;
  String? _error;
  List<_Pkg> _packages = const [];
  bool _configured = true;
  String _payType = 'alipay';
  String? _selectedId;
  bool _submitting = false;
  _OrderResp? _order;
  Timer? _poll;
  int _pollCount = 0;
  bool _paid = false;
  int? _newBalance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统浏览器 / 支付宝 / 微信回到 App 时立即核对一次到账状态。
    if (state == AppLifecycleState.resumed) _checkStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  String? get _token => AppScope.of(context).token;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await MjHttp.instance.getJson(
        '/api/purchase/packages',
        token: _token,
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.setString('mj_purchase_packages_cache', jsonEncode(map));
      } catch (_) {}
      final list = ((map['packages'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => _Pkg.fromJson(e.cast<String, dynamic>()))
          .toList();
      if (!mounted) return;
      setState(() {
        _packages = list;
        _configured = map['configured'] != false;
        _loading = false;
        if (_selectedId == null ||
            !list.any((p) => p.id == _selectedId && !p.soldOut)) {
          final first = list.where((p) => !p.soldOut).toList();
          _selectedId = first.isEmpty ? null : first.first.id;
        }
      });
    } catch (e) {
      Map<String, dynamic>? cached;
      try {
        final sp = await SharedPreferences.getInstance();
        final raw = sp.getString('mj_purchase_packages_cache');
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) cached = decoded.cast<String, dynamic>();
        }
      } catch (_) {}
      if (!mounted) return;
      if (cached != null) {
        final list = ((cached['packages'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => _Pkg.fromJson(e.cast<String, dynamic>()))
            .toList();
        setState(() {
          _packages = list;
          _configured = cached!['configured'] != false;
          _loading = false;
          _error = list.isEmpty ? _humanize(e) : null;
        });
        return;
      }
      setState(() {
        _loading = false;
        _error = _humanize(e);
      });
    }
  }

  String _humanize(Object e) {
    if (e is MjApiException) {
      try {
        final body = e.body;
        final m = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(body);
        if (m != null) return m.group(1)!;
      } catch (_) {}
      if (e.needsAuth) return '请先登录后再充值。';
      if (e.statusCode == 503) return '充值服务暂时不可用，请稍后再试。';
    }
    return MjUxCopy.friendlyError(
      e,
      fallback: '网络不太稳定，请检查网络后重试。',
    );
  }

  Future<void> _submit() async {
    final state = AppScope.of(context);
    if (state.token == null) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AuthPage()),
      );
      return;
    }
    final pkg = _firstWhereOrNull(_packages, (p) => p.id == _selectedId);
    if (pkg == null || pkg.soldOut || _submitting) return;
    final payName = _payType == 'wxpay' ? '微信支付' : '支付宝';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.inkRaised,
        title: Text(
          '确认积分充值',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 17,
            color: MjColors.textPrimary,
          ),
        ),
        content: Text(
          '即将购买「${pkg.title}」，支付金额 ¥${pkg.price}，支付方式：$payName。\n\n点击「确认支付」后将打开支付页面，付款完成返回本页会自动到账。',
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
            child: Text('再想想', style: TextStyle(color: MjColors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              '确认支付',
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
    });
    try {
      final res = await MjHttp.instance.postJson(
        '/api/purchase/order',
        token: _token,
        body: {'packageId': pkg.id, 'payType': _payType},
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      final order = _OrderResp.fromJson(map);
      if (!mounted) return;
      setState(() {
        _order = order;
        _paid = false;
        _newBalance = null;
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
    if (order == null || _paid) return;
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
          _newBalance = (map['balance'] as num?)?.toInt();
        });
        await AppScope.of(context).refreshUser();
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
      if (!mounted) return;
      if (!ok) {
        setState(() => _error = '未能唤起系统浏览器，请确认设备已安装浏览器后点「刷新状态」。');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = '未能唤起系统浏览器，请确认设备已安装浏览器后点「刷新状态」。');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final loggedIn = state.token != null;
    final selected = _firstWhereOrNull(_packages, (p) => p.id == _selectedId);
    return MjPageShell(
      title: '积分充值',
      subtitle: '积分充值 · 明细与权益',
      scroll: false,
      child: RefreshIndicator(
        color: MjColors.goldBright,
        backgroundColor: MjColors.inkRaised,
        onRefresh: _load,
        child: ListView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(
            0,
            MjGrid.s1,
            0,
            MediaQuery.of(context).viewPadding.bottom + 128,
          ),
          children: [
              // 当前积分
              MjGlassCard(
                tint: MjColors.glowInk,
                child: Row(
                  children: [
                    Icon(Icons.toll_outlined,
                        size: 20, color: MjColors.goldLine),
                    const SizedBox(width: MjGrid.s3),
                    Expanded(
                      child: Text(
                        '当前积分',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      loggedIn ? fmtPoints(state.points) : '未登录',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 24,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              Text(
                '官方直充 · 支付宝 / 微信支付 · 到账自动入账。'
                '积分仅用于 AI 解读、音乐搜索等应用内服务，不可提现。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  height: 1.7,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: MjGrid.s5),
              if (_loading)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: MjGrid.s10),
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: MjColors.goldLine,
                    ),
                  ),
                )
              else if (_packages.isEmpty)
                _MessageCard(
                  text: _error ?? '暂时没有可购买的套餐，请稍后再试。',
                  actionLabel: '重新加载',
                  onAction: _load,
                )
              else ...[
                // 已创建订单待支付
                if (_order != null && !_paid) _pendingCard(),
                // 已到账
                if (_paid) _paidCard(),
                const SizedBox(height: MjGrid.s3),
                for (final p in _packages) ...[
                  _PackageCard(
                    pkg: p,
                    selected: p.id == _selectedId,
                    rewards: state.rewards,
                    onTap: p.soldOut
                        ? null
                        : () => setState(() => _selectedId = p.id),
                  ),
                  const SizedBox(height: MjGrid.s3),
                ],
                const SizedBox(height: MjGrid.s2),
                Text(
                  '支付方式',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    letterSpacing: 1,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                Row(
                  children: [
                    Expanded(
                      child: _PayTypeChip(
                        label: '支付宝',
                        icon: Icons.account_balance_wallet_outlined,
                        active: _payType == 'alipay',
                        onTap: () => setState(() => _payType = 'alipay'),
                      ),
                    ),
                    const SizedBox(width: MjGrid.s3),
                    Expanded(
                      child: _PayTypeChip(
                        label: '微信支付',
                        icon: Icons.chat_bubble_outline,
                        active: _payType == 'wxpay',
                        onTap: () => setState(() => _payType = 'wxpay'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MjGrid.s4),
                if (!_configured)
                  Padding(
                    padding: EdgeInsets.only(bottom: MjGrid.s3),
                    child: Text(
                      '支付通道正在维护，暂时无法下单。',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.error,
                      ),
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MjGrid.s3),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        height: 1.6,
                        color: MjColors.error,
                      ),
                    ),
                  ),
                if (!loggedIn)
                  MjPillButton(
                    label: '登录后充值',
                    expand: true,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AuthPage()),
                    ),
                  )
                else
                  MjPillButton(
                    label: _submitting
                        ? '正在创建订单…'
                        : selected == null
                            ? '请选择套餐'
                            : '立即支付 ¥${selected.price}',
                    expand: true,
                    onPressed: (_submitting ||
                            selected == null ||
                            !_configured)
                        ? null
                        : _submit,
                  ),
                const SizedBox(height: MjGrid.s3),
                Text(
                  '支付完成后请回到本页，通常 3～10 秒内自动到账；'
                  '如长时间未到账，请保留订单号联系客服。',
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
        ),
    );
  }

  Widget _pendingCard() {
    final o = _order!;
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s4),
      child: MjInkPaper(
        radius: MjRadius.outer,
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: MjColors.goldBright,
                ),
              ),
              SizedBox(width: 8),
              Text(
                '等待支付',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.goldBright,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '订单号 ${o.outTradeNo} · ¥${o.money} · ${fmtPoints(o.points)} 积分',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Expanded(
                child: MjPillButton(
                  label: '继续支付',
                  expand: true,
                  onPressed: _openInBrowser,
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: MjPillButton(
                  label: '刷新状态',
                  expand: true,
                  filled: false,
                  onPressed: _checkStatus,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          GestureDetector(
            onTap: _openInBrowser,
            child: Text(
              '在系统浏览器中重新打开支付页',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.goldLine,
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _paidCard() {
    final o = _order!;
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s4),
      child: MjInkPaper(
        radius: MjRadius.outer,
        padding: const EdgeInsets.all(MjGrid.s4),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_outline,
                  size: 18, color: MjColors.jade),
              SizedBox(width: 8),
              Text(
                '充值成功，积分已到账',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.jade,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '+${o.points} 积分 · 订单号 ${o.outTradeNo}'
            '${_newBalance != null ? ' · 当前余额 $_newBalance' : ''}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({
    required this.pkg,
    required this.selected,
    required this.onTap,
    this.rewards,
  });

  final _Pkg pkg;
  final bool selected;
  final VoidCallback? onTap;
  final MjRewards? rewards;

  @override
  Widget build(BuildContext context) {
    final disabled = pkg.soldOut;
    final usage = packageUsageSummary(
      pkg.points,
      quickCost: rewards?.quick,
      fullCost: rewards?.full,
    );
    return Opacity(
      opacity: disabled ? 0.45 : 1,
      child: MjInkPaper(
        radius: MjRadius.outer,
        padding: const EdgeInsets.all(MjGrid.s4),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            pkg.title,
                            style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 16,
                              color: MjColors.textPrimary,
                              letterSpacing: 0.5,
                            ),
                          ),
                          if (pkg.badge != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(MjRadius.pill),
                                border: Border.all(
                                  color: MjColors.goldLine.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Text(
                                disabled ? '已购' : pkg.badge!,
                                style: TextStyle(
                                  fontFamily: MjFont.sans,
                                  fontSize: 9.5,
                                  color: MjColors.goldBright,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        pkg.desc,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.5,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: MjGrid.s2),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (selected)
                      Padding(
                        padding: EdgeInsets.only(bottom: 3),
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: MjColors.goldBright,
                        ),
                      ),
                    Text(
                      '¥${pkg.price}',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 20,
                        height: 1.1,
                        color: MjColors.goldBright,
                      ),
                    ),
                    if (pkg.original != pkg.price)
                      Text(
                        '¥${pkg.original}',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10.5,
                          color: MjColors.textMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: MjGrid.s2),
            Text(
              usage,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PayTypeChip extends StatelessWidget {
  const _PayTypeChip({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: SizedBox(
        height: 46,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 16,
                color: active ? MjColors.goldBright : MjColors.textMuted),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                color: active ? MjColors.goldBright : MjColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });
  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MjGrid.s5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.outer),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_off, size: 38, color: MjColors.textMuted),
          const SizedBox(height: MjGrid.s3),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.7,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          MjPillButton(label: actionLabel, filled: false, onPressed: onAction),
        ],
      ),
    );
  }
}

/// 收银台（第三方支付页）：只负责展示并完成支付，回到上一页由订单轮询确认结果。
