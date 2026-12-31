/// 模型身份群组 —— 原生内购页（v2.6.2）
///
///   GET  /api/purchase/model-packages  模型群组套餐与当前已开通群组
///   POST /api/purchase/model-order     创建模型群组订单并返回收银台地址
///   GET  /api/purchase/status          轮询订单；支付成功后自动解锁群组
///
/// 支付沿用系统默认浏览器 / 支付 App 打开服务端收银台，应用内零 WebView。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/tokens.dart';
import '../remote/api_client.dart';
import '../state/app_state.dart';
import '../state/ux_copy.dart';
import '../widgets/ink_paper.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';

const Map<String, String> _kGroupNames = {
  'deepseek': 'DeepSeek',
  'chatgpt': 'ChatGPT',
  'gemini': 'Gemini',
  'claude': 'Claude',
  'glm': 'GLM',
  'qwen': '千问',
  'hunyuan': '混元',
  'kimi': 'Kimi',
  'mimo': 'Mimo',
  'minimax': 'MiniMax',
  'stepfun': '阶跃星辰',
  'other_cn': '其他模型',
};

class _ModelGroupPkg {
  _ModelGroupPkg.fromJson(Map<String, dynamic> m)
      : id = '${m['id']}',
        title = '${m['title'] ?? ''}',
        price = '${m['price'] ?? ''}',
        original = '${m['original'] ?? m['price'] ?? ''}',
        tag = '${m['tag'] ?? ''}',
        desc = '${m['desc'] ?? ''}',
        badge = (m['badge'] ?? '').toString(),
        groups = ((m['groups'] as List?) ?? const [])
            .map((e) => '$e')
            .toList(growable: false);

  final String id;
  final String title;
  final String price;
  final String original;
  final String tag;
  final String desc;
  final String badge;
  final List<String> groups;

  double get priceValue => double.tryParse(price) ?? 0;
  double get originalValue => double.tryParse(original) ?? priceValue;
  bool get hasDiscount => originalValue > priceValue + 0.001;
}

class _ModelOrderResp {
  _ModelOrderResp.fromJson(Map<String, dynamic> m)
      : outTradeNo = '${m['outTradeNo'] ?? ''}',
        payUrl = '${m['payUrl'] ?? ''}',
        title = '${m['title'] ?? ''}',
        money = '${m['money'] ?? ''}';

  final String outTradeNo;
  final String payUrl;
  final String title;
  final String money;
}

class ModelGroupPurchasePage extends StatefulWidget {
  const ModelGroupPurchasePage({super.key});

  @override
  State<ModelGroupPurchasePage> createState() => _ModelGroupPurchasePageState();
}

class _ModelGroupPurchasePageState extends State<ModelGroupPurchasePage>
    with WidgetsBindingObserver {
  bool _loading = true;
  String? _error;
  bool _configured = true;
  List<_ModelGroupPkg> _packages = const [];
  Set<String> _groups = {'deepseek'};
  String _payType = 'alipay';
  String? _selectedId;
  bool _submitting = false;
  _ModelOrderResp? _order;
  Timer? _poll;
  int _pollCount = 0;
  bool _paid = false;
  String? _notice;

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

  String? get _token => AppScope.of(context).token;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await MjHttp.instance.getJson(
        '/api/purchase/model-packages',
        token: _token,
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      final list = ((map['packages'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => _ModelGroupPkg.fromJson(e.cast<String, dynamic>()))
          .toList();
      final gs = ((map['groups'] as List?) ?? const ['deepseek'])
          .map((e) => '$e')
          .toSet();
      if (!mounted) return;
      setState(() {
        _packages = list;
        _groups = gs;
        _configured = map['configured'] != false;
        _loading = false;
        final available = list.where((p) => !_isOwned(p, gs)).toList();
        final current = _selectedId == null ? null : _find(_selectedId!);
        if (current == null || _isOwned(current, gs)) {
          _selectedId = available.isEmpty ? null : available.first.id;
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

  _ModelGroupPkg? _find(String id) {
    for (final p in _packages) {
      if (p.id == id) return p;
    }
    return null;
  }

  bool _isOwned(_ModelGroupPkg p, Set<String> groups) =>
      p.groups.every(groups.contains);

  String _humanize(Object e) {
    if (e is MjApiException) {
      try {
        final m = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(e.body);
        if (m != null) return m.group(1)!;
      } catch (_) {}
      if (e.needsAuth) return '请先登录后再购买。';
      if (e.statusCode == 503) return '支付服务暂时不可用，请稍后再试。';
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
    final pkg = _find(_selectedId ?? '');
    if (pkg == null || _isOwned(pkg, _groups) || _submitting) return;
    final payName = _payType == 'wxpay' ? '微信支付' : '支付宝';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.inkRaised,
        title: Text(
          '确认解锁模型群组',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 17,
            color: MjColors.textPrimary,
          ),
        ),
        content: Text(
          '即将解锁「${pkg.title}」，支付金额 ¥${pkg.price}，支付方式：$payName。\n\n支付成功后会自动解锁到当前账号，已拥有的群组不会重复扣费。',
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
      _notice = null;
      _paid = false;
    });
    try {
      final res = await MjHttp.instance.postJson(
        '/api/purchase/model-order',
        token: _token,
        body: {'packageId': pkg.id, 'payType': _payType},
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      final order = _ModelOrderResp.fromJson(map);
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
        final gs = (map['modelGroups'] as List?)?.map((e) => '$e').toSet();
        setState(() {
          _paid = true;
          _notice = '支付成功，模型群组已解锁。';
          if (gs != null && gs.isNotEmpty) _groups = gs;
          _selectedId = null;
        });
        await AppScope.of(context).refreshUser();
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
        setState(() => _error = '未能唤起系统浏览器，请确认设备已安装浏览器后点「刷新状态」。');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = '未能唤起系统浏览器，请确认设备已安装浏览器后点「刷新状态」。');
      }
    }
  }

  String _groupNames(Iterable<String> ids) => ids
      .map((g) => _kGroupNames[g] ?? g)
      .join(' · ');

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final selected = _find(_selectedId ?? '');
    final ownedNames = _groupNames(_groups);
    return MjPageShell(
      title: '模型身份群组',
      subtitle: '按需解锁 · 支付成功自动开通',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MjGlassCard(
            tint: MjColors.glowInk,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.toll_outlined, size: 20, color: MjColors.goldLine),
                    const SizedBox(width: MjGrid.s3),
                    Expanded(
                      child: Text(
                        '默认免费开通 DeepSeek',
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
                Text(
                  '其他模型群组按需解锁，支付成功后自动发放到当前账号。'
                  '当前已开通：$ownedNames',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.7,
                    color: MjColors.textSecondary,
                  ),
                ),
                if (state.user?.email != null && state.user!.email.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '发放账号：${state.user!.email}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),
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
            MjPaperCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _error ?? '暂时没有可购买的模型群组套餐，请稍后再试。',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      color: MjColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: MjGrid.s3),
                  MjPillButton(label: '重新加载', onPressed: _load),
                ],
              ),
            )
          else ...[
            for (final p in _packages) ...[
              _ModelGroupCard(
                pkg: p,
                owned: _isOwned(p, _groups),
                selected: p.id == _selectedId,
                onTap: _isOwned(p, _groups)
                    ? null
                    : () => setState(() => _selectedId = p.id),
              ),
              const SizedBox(height: MjGrid.s3),
            ],
            Text(
              '购买须知：支付成功后自动解锁到当前账号，无需手动操作；'
              '若已拥有对应群组则不会重复购买。',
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
      bottom: _loading || _packages.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _PayChip(
                          label: '支付宝',
                          active: _payType == 'alipay',
                          onTap: () => setState(() => _payType = 'alipay'),
                        ),
                      ),
                      const SizedBox(width: MjGrid.s3),
                      Expanded(
                        child: _PayChip(
                          label: '微信支付',
                          active: _payType == 'wxpay',
                          onTap: () => setState(() => _payType = 'wxpay'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: MjGrid.s2),
                  MjPillButton(
                    key: const ValueKey('model-group-buy-button'),
                    label: _paid
                        ? '已解锁'
                        : selected == null
                            ? '请选择模型群组'
                            : _submitting
                                ? '正在创建订单…'
                                : state.token == null
                                    ? '登录后购买'
                                    : '立即购买 ¥${selected.price}',
                    expand: true,
                    onPressed: (_submitting || selected == null || _paid)
                        ? null
                        : _submit,
                  ),
                ],
              ),
            ),
    );
  }
}

class _ModelGroupCard extends StatelessWidget {
  const _ModelGroupCard({
    required this.pkg,
    required this.owned,
    required this.selected,
    required this.onTap,
  });

  final _ModelGroupPkg pkg;
  final bool owned;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      tint: selected ? MjColors.goldLine.withValues(alpha: 0.12) : null,
      onTap: onTap,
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
                  pkg.tag,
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
                  pkg.title,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              if (owned)
                Text(
                  '已解锁',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.goldBright,
                  ),
                )
              else if (selected)
                Icon(Icons.check_circle_rounded,
                    size: 18, color: MjColors.goldBright),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pkg.desc,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              height: 1.6,
              color: MjColors.textSecondary,
            ),
          ),
          if (pkg.groups.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              '包含：${pkg.groups.map((g) => _kGroupNames[g] ?? g).join(' · ')}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5,
                color: MjColors.textMuted,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '¥${pkg.price}',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  color: MjColors.goldBright,
                ),
              ),
              if (pkg.hasDiscount) ...[
                const SizedBox(width: 6),
                Text(
                  '¥${pkg.original}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.textMuted,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
              if (pkg.badge.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  pkg.badge,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10,
                    color: MjColors.goldBright,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PayChip extends StatelessWidget {
  const _PayChip({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(MjRadius.pill),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.25),
          ),
          color: active
              ? MjColors.goldLine.withValues(alpha: 0.12)
              : Colors.transparent,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            color: active ? MjColors.goldBright : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
