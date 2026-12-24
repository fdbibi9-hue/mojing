/// 邮箱验证：发送验证码 → 输入 6 位码 → 验证通过（解读 9 折）。
///
/// 接口口径（认证服务）：
/// - 发码：`POST /api/auth/v1/auth/email/resend`（登录态）→ 按账号状态发 verify/register 码
/// - 核销：`POST /api/auth/v1/auth/email/confirm-code` body `{email, code}`
/// 注意不是 `/email/send-code`（那是登录码，purpose=login，不能用来验证邮箱）。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../remote/auth_api.dart';
import '../state/app_state.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

class EmailVerifyPage extends StatefulWidget {
  const EmailVerifyPage({super.key, required this.email});

  final String email;

  @override
  State<EmailVerifyPage> createState() => _EmailVerifyPageState();
}

class _EmailVerifyPageState extends State<EmailVerifyPage> {
  final AuthApi _api = const AuthApi();
  late final TextEditingController _email;
  final _code = TextEditingController();

  bool _sending = false;
  bool _confirming = false;
  bool _verified = false;
  String? _error;
  String? _info;
  int _countdown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.email.trim());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startCountdown([int seconds = 60]) {
    _timer?.cancel();
    setState(() => _countdown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_countdown <= 1) {
        t.cancel();
        setState(() => _countdown = 0);
      } else {
        setState(() => _countdown -= 1);
      }
    });
  }

  String _humanize(Object e) {
    final s = e.toString();
    if (s.contains('tooManyRequests') || s.contains('429')) {
      return '发送太频繁了，请稍等一会儿再试';
    }
    if (s.contains('emailMismatch')) {
      return '只能验证当前登录账号本人的邮箱';
    }
    if (s.contains('emailCodeTooManyAttempts')) {
      return '验证码错误次数过多，请重新发送验证码';
    }
    if (s.contains('emailCodeExpired') || s.contains('过期')) {
      return '验证码已过期，请重新发送';
    }
    if (s.contains('invalidEmailCode') || s.contains('422')) {
      return '验证码不正确，请检查后重试';
    }
    if (s.contains('邮箱已验证') || s.contains('already_verified')) {
      return '这个邮箱已经验证过了';
    }
    if (s.contains('SocketException') || s.contains('Connection')) {
      return '网络不可用，请检查连接';
    }
    if (s.contains('401') || s.contains('需要先登录')) {
      return '登录已失效，请重新登录';
    }
    if (s.contains('400') || s.contains('Bad request')) {
      return '请求未通过校验，请确认邮箱与验证码';
    }
    return '操作失败，请稍后重试';
  }

  String _ownEmail(AppState state) {
    final u = state.user?.email.trim() ?? '';
    return u.isNotEmpty ? u : _email.text.trim();
  }

  Future<void> _send() async {
    final state = AppScope.read(context);
    final token = state.token;
    final email = _ownEmail(state);
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = '请输入有效邮箱');
      return;
    }
    if (token == null || token.isEmpty) {
      setState(() => _error = '登录已失效，请重新登录');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _info = null;
    });
    try {
      final r = await _api.sendVerifyCode(token: token, email: email);
      if (!mounted) return;
      if (r.alreadyVerified) {
        await _onVerified(message: '邮箱已验证，无需重复验证');
        return;
      }
      setState(() {
        _info = r.expiresMinutes != null
            ? '验证码已发送到 $email，${r.expiresMinutes} 分钟内有效'
            : '验证码已发送到 $email，请查收（含垃圾箱）';
      });
      _startCountdown(60);
    } catch (e) {
      if (mounted) setState(() => _error = _humanize(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirm() async {
    final state = AppScope.read(context);
    final token = state.token;
    final email = _ownEmail(state);
    final code = _code.text.trim();
    if (token == null || token.isEmpty) {
      setState(() => _error = '登录已失效，请重新登录');
      return;
    }
    if (code.length < 4) {
      setState(() => _error = '请输入邮箱收到的验证码');
      return;
    }
    setState(() {
      _confirming = true;
      _error = null;
    });
    try {
      final r = await _api.confirmEmailCode(token: token, email: email, code: code);
      await _onVerified(message: r.message);
    } catch (e) {
      if (mounted) setState(() => _error = _humanize(e));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _onVerified({required String message}) async {
    final state = AppScope.read(context);
    await state.refreshUser();
    if (!mounted) return;
    setState(() {
      _verified = true;
      _info = message.isEmpty ? '邮箱验证成功' : message;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final verified = _verified || (state.rewards?.emailVerified ?? false);
    final ownEmail = _ownEmail(state);
    if (_email.text.trim() != ownEmail && ownEmail.isNotEmpty) {
      _email.text = ownEmail;
    }

    return MjPageShell(
      title: '验证邮箱',
      subtitle: '验证后 AI 解读享受会员折扣（约 9 折）',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MjGlassCard(
            tint: MjColors.glowInk,
            child: Row(
              children: [
                Icon(
                  verified ? Icons.verified_rounded : Icons.mark_email_unread_outlined,
                  size: 22,
                  color: verified ? MjColors.jade : MjColors.goldLine,
                ),
                const SizedBox(width: MjGrid.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        verified ? '邮箱已验证' : '邮箱尚未验证',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: MjColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        verified
                            ? '已解锁邮箱验证折扣，无需再次操作。'
                            : '输入邮箱收到的验证码即可完成验证；未验证不影响登录与排盘。',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: MjFont.caption,
                          height: 1.6,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s5),
          if (!verified) ...[
            _Field(
              label: '验证邮箱（当前账号本人邮箱）',
              controller: _email,
              hint: 'you@example.com',
              keyboard: TextInputType.emailAddress,
              readOnly: true,
            ),
            Row(
              children: [
                Expanded(
                  child: _Field(
                    label: '验证码',
                    controller: _code,
                    hint: '6 位数字验证码',
                    keyboard: TextInputType.number,
                  ),
                ),
                const SizedBox(width: MjGrid.s2),
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s4),
                  child: OutlinedButton(
                    onPressed: (_sending || _countdown > 0) ? null : _send,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(112, 46),
                      side: BorderSide(color: MjColors.goldLine, width: 1),
                      foregroundColor: MjColors.goldBright,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(
                      _sending
                          ? '发送中…'
                          : _countdown > 0
                              ? '${_countdown}s 后重发'
                              : '发送验证码',
                    ),
                  ),
                ),
              ],
            ),
            MjPillButton(
              label: _confirming ? '验证中…' : '确认验证',
              expand: true,
              onPressed: _confirming ? null : _confirm,
            ),
            const SizedBox(height: MjGrid.s3),
            if (_info != null)
              MjNotice(text: _info!, tone: MjNoticeTone.info),
            if (_error != null) ...[
              const SizedBox(height: MjGrid.s2),
              MjNotice(text: _error!, tone: MjNoticeTone.error),
            ],
            const SizedBox(height: MjGrid.s3),
            const MjDisclaimer(
              '验证码只会发送到当前账号绑定的邮箱，请查收（含垃圾箱），请勿把验证码告诉他人。验证后享积分 9 折；如有邀请关系，双方邀请奖励也会同时到账。',
            ),
          ],
          if (verified) ...[
            if (_info != null)
              MjNotice(text: _info!, tone: MjNoticeTone.info),
            const SizedBox(height: MjGrid.s4),
            MjPillButton(
              label: '返回',
              expand: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboard,
    this.readOnly = false,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              letterSpacing: 1.2,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          TextField(
            controller: controller,
            keyboardType: keyboard,
            readOnly: readOnly,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 15,
              color: MjColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 14,
                color: MjColors.textMuted,
              ),
              filled: true,
              fillColor: MjColors.inkRaised,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s4,
                vertical: MjGrid.s3,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x33)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: MjColors.goldLine, width: 1.2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}