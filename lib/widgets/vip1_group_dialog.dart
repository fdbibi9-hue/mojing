import '../ui_kit.dart';

import '../design/tokens.dart';
import '../remote/api_client.dart';
import '../state/app_state.dart';

/// 一级会员排盘完成后弹窗：必须从付费模型群组中任选 3 个；选定后服务端锁定不可更改。
///
/// 只对「一级会员 + 尚未选择任何群组」生效；二级会员/免费用户/已选定用户静默跳过。
Future<void> maybeShowVip1GroupPicker(BuildContext context) async {
  final state = AppScope.maybeRead(context);
  final token = state?.token;
  if (token == null || token.isEmpty) return;
  dynamic raw;
  try {
    raw = await MjHttp.instance.getJson(
      '/api/membership/plans',
      token: token,
    );
  } catch (_) {
    return;
  }
  if (raw is! Map) return;
  final map = raw.cast<String, dynamic>();
  final membership = map['membership'];
  if (membership is! Map) return;
  final m = membership.cast<String, dynamic>();
  final level = (m['level'] is num)
      ? (m['level'] as num).toInt()
      : int.tryParse('${m['level']}') ?? 0;
  final selected = ((m['selectedGroups'] as List?) ?? const [])
      .map((e) => '$e')
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
  if (level != 1 || selected.isNotEmpty) return;
  final rawGroups = ((map['groups'] as List?) ?? const []).whereType<Map>();
  final groups = [
    for (final g in rawGroups)
      if (g['vip1Selectable'] == true)
        (id: '${g['id'] ?? ''}', name: '${g['name'] ?? g['id'] ?? ''}'),
  ].where((g) => g.id.isNotEmpty).toList(growable: false);
  if (groups.length < 3 || !context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Vip1GroupDialog(groups: groups, token: token),
  );
}

String _humanize(Object e) {
  if (e is MjApiException) {
    try {
      final body = e.body.trim();
      if (body.startsWith('{')) {
        final m = Map<String, dynamic>.from((body as dynamic) as Map);
        final msg = m['message'];
        if (msg is String && msg.isNotEmpty) return msg;
        final err = m['error'];
        if (err is String && err.isNotEmpty) return err;
      } else if (body.isNotEmpty) {
        return body.length > 120 ? body.substring(0, 120) : body;
      }
    } catch (_) {}
  }
  return '保存失败，请稍后再试。';
}

class _Vip1GroupDialog extends StatefulWidget {
  const _Vip1GroupDialog({required this.groups, required this.token});
  final List<({String id, String name})> groups;
  final String token;

  @override
  State<_Vip1GroupDialog> createState() => _Vip1GroupDialogState();
}

class _Vip1GroupDialogState extends State<_Vip1GroupDialog> {
  final Set<String> _picked = {};
  bool _saving = false;
  String? _error;

  Future<void> _confirm() async {
    if (_picked.length != 3 || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await MjHttp.instance.postJson(
        '/api/membership/select-groups',
        token: widget.token,
        body: {'groups': _picked.toList()},
      );
      if (!mounted) return;
      final state = AppScope.maybeRead(context);
      state?.refreshUser();
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              '已解锁所选的 3 个模型群组。',
              style: TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _humanize(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.outer),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [MjColors.inkRaised, MjColors.inkCard],
          ),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.5)),
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '一级会员 · 选择模型群组',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '你已开通一级会员，可任选 3 个付费模型群组解锁（每个群组代表一组同系模型；DeepSeek 免费默认可用）。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  height: 1.65,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in widget.groups)
                    _chip(g.id, g.name),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '已选 ${_picked.length}/3',
                key: const ValueKey('vip1-dialog-count'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  color: MjColors.goldLine,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  key: const ValueKey('vip1-dialog-error'),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    color: MjColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                '选择后以后就不能更改了，请谨慎选择。',
                key: const ValueKey('vip1-dialog-irreversible-note'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10.5,
                  height: 1.5,
                  color: MjColors.goldLine,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: Text(
                      '稍后再选',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    key: const ValueKey('vip1-dialog-confirm'),
                    onPressed:
                        (_picked.length == 3 && !_saving) ? _confirm : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: MjColors.goldBright,
                      foregroundColor: MjColors.textOnGold,
                      disabledBackgroundColor:
                          MjColors.goldBright.withValues(alpha: 0.18),
                      disabledForegroundColor: MjColors.textMuted,
                    ),
                    child: Text(
                      _saving ? '保存中…' : '确认选择',
                      style: const TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String id, String name) {
    final on = _picked.contains(id);
    return GestureDetector(
      key: ValueKey('vip1-dialog-group-$id'),
      onTap: _saving
          ? null
          : () {
              setState(() {
                if (on) {
                  _picked.remove(id);
                } else if (_picked.length < 3) {
                  _picked.add(id);
                } else {
                  _error = '最多选择 3 个模型群组。';
                }
              });
            },
      child: AnimatedContainer(
        duration: MjMotion.micro,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: on
              ? MjColors.goldBright
              : MjColors.surfaceSubtle,
          border: Border.all(
            color: on ? MjColors.goldBright : MjColors.hairline,
          ),
        ),
        child: Text(
          name,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            color: on ? MjColors.textOnGold : MjColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
