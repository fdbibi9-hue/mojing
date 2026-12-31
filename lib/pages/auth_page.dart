/// 登录 / 注册 / 找回密码。
///
/// 一个页面三种模式，用分段控件切换。不拆三个页面：
/// 这三种操作的用户是同一批人、在同一时刻需要来回切，
/// 拆页只增加跳转层级。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../remote/auth_api.dart';
import '../state/app_state.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

enum _Mode { login, register, forgot }

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  _Mode _mode = _Mode.login;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _invite = TextEditingController();
  final _code = TextEditingController();
  final _captchaAnswer = TextEditingController();

  /// 服务端签发的人机验证（注册专用）
  String? _captchaToken;
  String? _captchaQuestion;
  bool _captchaLoading = false;

  bool _busy = false;
  bool _sending = false;
  int _cooldown = 0;
  Timer? _timer;

  /// 找回密码第二步：验证码已发出，进入「验证码 + 新密码」表单。
  bool _resetSent = false;
  bool _emailPrefillDone = false;

  String? _error;
  String? _info;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_emailPrefillDone) return;
    _emailPrefillDone = true;
    if (_email.text.isEmpty) {
      final last = AppScope.maybeRead(context)?.lastUserEmail;
      if (last != null && last.isNotEmpty) {
        _email.text = last;
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _invite.dispose();
    _code.dispose();
    _captchaAnswer.dispose();
    super.dispose();
  }

  bool _isEmail(String v) {
    final t = v.trim();
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown--);
      }
    });
  }

  /// 拉取/刷新服务端人机验证题目（不发任何邮件）
  Future<void> _loadCaptcha() async {
    if (_captchaLoading) return;
    setState(() {
      _captchaLoading = true;
      _captchaAnswer.clear();
    });
    try {
      final c = await const AuthApi().fetchRegisterCaptcha();
      if (!mounted) return;
      setState(() {
        _captchaToken = c.token;
        _captchaQuestion = c.question;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _captchaToken = null;
          _captchaQuestion = null;
          _error = humanizeAuthError(e);
        });
      }
    } finally {
      if (mounted) setState(() => _captchaLoading = false);
    }
  }

  /// 找回密码发码
  Future<void> _sendResetCode() async {
    final email = _email.text.trim();
    if (!_isEmail(email)) {
      setState(() => _error = '请先填写正确的邮箱地址');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _info = null;
    });
    try {
      await AppScope.read(context).forgotPassword(email);
      if (!mounted) return;
      setState(() {
        _resetSent = true;
        _info = '重置验证码已发送到 $email，请查收邮箱（含垃圾箱）';
      });
      _startCooldown();
    } catch (e) {
      if (mounted) setState(() => _error = humanizeAuthError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _submit() async {
    final state = AppScope.read(context);
    final email = _email.text.trim();
    final password = _password.text;

    if (email.isEmpty) {
      setState(() => _error = _mode == _Mode.login ? '请输入邮箱或用户名' : '请输入邮箱');
      return;
    }
    if (_mode != _Mode.login && !_isEmail(email)) {
      setState(() => _error = '请输入正确的邮箱地址');
      return;
    }

    // 注册与重置的本地校验
    if (_mode == _Mode.register) {
      if (password.length < 8) {
        setState(() => _error = '密码至少 8 位（建议字母 + 数字组合）');
        return;
      }
      if (_confirm.text != password) {
        setState(() => _error = '两次输入的密码不一致');
        return;
      }
      if (_invite.text.trim().length < 4) {
        setState(() => _error = '请填写邀请码（必须填写才能注册）');
        return;
      }
      if (_captchaToken == null || _captchaToken!.isEmpty) {
        setState(() => _error = '人机验证题目尚未加载成功，请点击「换一题」重试');
        _loadCaptcha();
        return;
      }
      if (_captchaAnswer.text.trim().isEmpty) {
        setState(() => _error = '请填写人机验证算式的答案');
        return;
      }
    }
    if (_mode == _Mode.forgot) {
      if (!_resetSent) {
        await _sendResetCode();
        return;
      }
      if (!RegExp(r'^\d{6}$').hasMatch(_code.text.trim())) {
        setState(() => _error = '请填写 6 位数字验证码');
        return;
      }
      if (password.length < 8) {
        setState(() => _error = '新密码至少 8 位');
        return;
      }
      if (_confirm.text != password) {
        setState(() => _error = '两次输入的新密码不一致');
        return;
      }
    }
    if (_mode == _Mode.login && password.isEmpty) {
      setState(() => _error = '请输入密码');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });

    try {
      switch (_mode) {
        case _Mode.login:
          await state.login(email: email, password: password);
          if (mounted) Navigator.of(context).pop();
        case _Mode.register:
          try {
            await state.register(
              email: email,
              password: password,
              inviteCode: _invite.text.trim(),
              captchaToken: _captchaToken!,
              captchaAnswer: _captchaAnswer.text.trim(),
            );
          } catch (e) {
            // 人机验证一次性核销（无论成败都换一道新题，防止用户拿旧题反复提交）
            if (mounted) unawaited(_loadCaptcha());
            rethrow;
          }
          if (!mounted) return;
          // 新流程：注册即登录、不发邮箱验证码；引导用户之后去「我的」里验证邮箱享 9 折。
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('注册成功！可在「我的 → 邮箱验证」验证邮箱，享 AI 解读 9 折。'),
              duration: Duration(seconds: 5),
            ),
          );
          Navigator.of(context).pop();
        case _Mode.forgot:
          await state.resetPasswordWithCode(
            email: email,
            code: _code.text.trim(),
            password: password,
          );
          _timer?.cancel();
          // 重置成功后直接用新密码自动登录，省掉用户再输一次密码、
          // 也避免「重置成功却停在登录页误以为失败」。
          try {
            await state.login(email: email, password: password);
            if (mounted) Navigator.of(context).pop();
            return;
          } catch (_) {
            if (!mounted) return;
            setState(() {
              _mode = _Mode.login;
              _resetSent = false;
              _password.clear();
              _confirm.clear();
              _code.clear();
              _cooldown = 0;
              _info = '密码已重置成功，请用新密码登录';
            });
          }
      }
    } catch (e) {
      if (mounted) setState(() => _error = humanizeAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_mode) {
      _Mode.login => '登录',
      _Mode.register => '注册',
      _Mode.forgot => '找回密码',
    };
    final subtitle = switch (_mode) {
      _Mode.login => '邮箱 / 用户名 + 密码',
      _Mode.register => '邮箱 + 邀请码 + 人机验证',
      _Mode.forgot => _resetSent ? '输入验证码并设置新密码' : '验证码将发送到你的邮箱',
    };

    return MjPageShell(
      title: title,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '排盘、AI 解读、人生 K 线、知识库与音乐，登录后使用。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.75,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final t in const ['免邮箱码注册', '人机验证', '本地排盘', '离线可用'])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MjGrid.s3,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.pill),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    t,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s5),

          // 页签：密码登录 / 注册（找回密码走下面的文字链，不占页签）
          if (_mode != _Mode.forgot)
            Row(
              children: [
                for (final m in const [_Mode.login, _Mode.register])
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: m == _Mode.login ? MjGrid.s2 : 0,
                      ),
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _mode = m;
                            _error = null;
                            _info = null;
                          });
                          if (m == _Mode.register && _captchaToken == null) {
                            _loadCaptcha();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _mode == m
                                  ? MjColors.goldBright
                                  : MjColors.goldLine.withValues(alpha: 0.22),
                            ),
                            color: _mode == m
                                ? MjColors.goldLine.withValues(alpha: 0.10)
                                : Colors.transparent,
                          ),
                          child: Text(
                            m == _Mode.login ? '密码登录' : '注册',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              fontWeight: _mode == m
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _mode == m
                                  ? MjColors.goldBright
                                  : MjColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: MjGrid.s5),

          if (_error != null) ...[
            MjNotice(
              text: _error!,
              tone: MjNoticeTone.error,
              action: _error!.contains('网络') ? _submit : null,
              actionLabel: '重试',
            ),
          ],
          if (_info != null) ...[
            MjNotice(text: _info!, tone: MjNoticeTone.info),
          ],

          // ── 邮箱 ─────────────────────────────────────────────
          _Field(
            label: _mode == _Mode.login ? '邮箱 / 用户名' : '邮箱',
            controller: _email,
            hint: _mode == _Mode.login
                ? 'QQ号@qq.com（推荐）或用户名'
                : 'QQ号@qq.com（建议 QQ 邮箱）',
            keyboard: TextInputType.emailAddress,
            enabled: !(_mode == _Mode.forgot && _resetSent),
          ),

          // ── 登录：密码 ────────────────────────────────────────
          if (_mode == _Mode.login)
            _Field(
              label: '密码',
              controller: _password,
              hint: '登录密码',
              obscure: true,
            ),

          // ── 注册：密码 / 确认密码 / 邀请码 / 人机验证 ───────────
          if (_mode == _Mode.register) ...[
            _Field(
              label: '密码',
              controller: _password,
              hint: '至少 8 位，建议字母 + 数字',
              obscure: true,
            ),
            _Field(
              label: '确认密码',
              controller: _confirm,
              hint: '再输入一次密码',
              obscure: true,
            ),
            _Field(
              label: '邀请码（必填）',
              controller: _invite,
              hint: '向已注册好友索取，如 ABCD-1234',
            ),
            _Field(
              label: '人机验证（算式：${_captchaLoading ? '加载中…' : (_captchaQuestion ?? '点右侧换一题')}）',
              controller: _captchaAnswer,
              hint: '填算式答案，如 12',
              keyboard: TextInputType.number,
              suffix: _CodeButton(
                text: _captchaLoading ? '出题中' : '换一题',
                onTap: _captchaLoading ? null : _loadCaptcha,
              ),
            ),
          ],

          // ── 找回密码：验证码 + 新密码 ─────────────────────────
          if (_mode == _Mode.forgot && _resetSent) ...[
            _Field(
              label: '邮箱验证码',
              controller: _code,
              hint: '6 位数字验证码',
              keyboard: TextInputType.number,
              suffix: _CodeButton(
                text: _sending
                    ? '发送中'
                    : _cooldown > 0
                        ? '${_cooldown}s 后重发'
                        : '重新发送',
                onTap: (_sending || _cooldown > 0) ? null : _sendResetCode,
              ),
            ),
            _Field(
              label: '新密码',
              controller: _password,
              hint: '至少 8 位',
              obscure: true,
            ),
            _Field(
              label: '确认新密码',
              controller: _confirm,
              hint: '再输入一次新密码',
              obscure: true,
            ),
          ],

          const SizedBox(height: MjGrid.s6),
          MjPillButton(
            label: _busy
                ? '处理中'
                : switch (_mode) {
                    _Mode.login => '登录',
                    _Mode.register => '注册并登录',
                    _Mode.forgot => _resetSent ? '重置密码' : '发送验证码',
                  },
            expand: true,
            onPressed: _busy ? null : _submit,
          ),

          const SizedBox(height: MjGrid.s3),
          TextButton(
            onPressed: () => setState(() {
              _mode = _mode == _Mode.forgot ? _Mode.login : _Mode.forgot;
              _resetSent = false;
              _error = null;
              _info = null;
              _code.clear();
              _password.clear();
              _confirm.clear();
            }),
            child: Text(
              _mode == _Mode.forgot ? '← 返回密码登录' : '忘记密码？找回 →',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                color: MjColors.goldLine,
              ),
            ),
          ),

          const SizedBox(height: MjGrid.s3),
          MjNotice(
            text: _mode == _Mode.register
                ? '注册只需填写邮箱、密码、邀请码并完成人机验证，不发送邮箱验证码。注册后可在「我的 → 邮箱验证」完成验证，享 AI 解读 9 折。'
                : '登录一次后会记住账户；断网时已登录状态仍可使用，未登录不能进入。',
            tone: MjNoticeTone.info,
          ),
          const SizedBox(height: MjGrid.s4),
          const MjDisclaimer(
            '账户体系与网页版共用同一认证服务，登录后积分、历史、'
            '解读记录在两端一致。密码只在传输时使用，不在本地留存。',
          ),
        ],
      ),
    );
  }
}

class _CodeButton extends StatelessWidget {
  const _CodeButton({required this.text, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(left: 8, top: 6, bottom: 6),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: enabled ? MjColors.goldBright : MjColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.keyboard,
    this.suffix,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboard;
  final Widget? suffix;
  final bool enabled;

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
              fontSize: MjFont.tiny,
              letterSpacing: 1.5,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboard,
            enabled: enabled,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.body,
              color: MjColors.textPrimary,
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              suffixIcon: suffix,
              suffixIconConstraints:
                  const BoxConstraints(minWidth: 0, minHeight: 0),
              hintStyle: TextStyle(color: MjColors.textMuted),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x33)),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: MjColors.goldLine),
              ),
              disabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x22)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}