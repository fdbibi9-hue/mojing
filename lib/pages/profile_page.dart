/// 我的 —— 对齐网页端 `/me`：账户、积分、设备画质、软件与更新、离线资源包。
///
/// 版式与网页端同一结构：
///   账户折子（passbook）+ 本地优先说明 → 四个快捷入口 → 离线资源与应用内更新
///   → 条款 / 隐私 / 退出 → 免责声明。
///
/// 这里不重复排盘逻辑，也不上传出生资料；只有登录、签到、积分流水与检查更新联网。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart'
    show MojingHotUpdate, ResourceVersionPage;

import '../app_flavor.dart';
import '../app_version.dart';
import '../data/changelog.dart';
import '../data/legal_docs.dart';
import '../design/tokens.dart';
import '../engine/types.dart';
import '../remote/auth_api.dart' show AuthApi, MjPointTx, MjRewards;
import '../state/app_state.dart';
import '../state/perf.dart';
import '../update/app_updater.dart';
import '../update/code_update_dialog.dart';
import '../update/hot_resource_reload.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';
import 'email_verify_page.dart';
import 'purchase_page.dart';
import 'music_page.dart';
import 'ai_history_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    this.onOpenChart,
    this.onOpenCatalog,
    this.onOpenKnowledge,
  });

  final ValueChanged<BirthInfo>? onOpenChart;
  final VoidCallback? onOpenCatalog;
  final VoidCallback? onOpenKnowledge;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String _resourceVersion = '';
  String _codeVersion = '';
  UpdateStatus? _update;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadVersions();
  }

  Future<void> _loadVersions() async {
    try {
      final rv = await AppUpdater.instance.currentResourceVersion().timeout(
        const Duration(seconds: 3),
      );
      final cv = await AppUpdater.instance.installedCodeVersion().timeout(
        const Duration(seconds: 3),
      );
      if (!mounted) return;
      setState(() {
        _resourceVersion = rv;
        _codeVersion = cv;
      });
    } catch (_) {
      // 版本读取失败不影响页面：保持空串，界面显示 —
    }
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _update = const UpdateStatus(
        phase: UpdatePhase.checking,
        progress: 0,
        message: '正在检查更新',
      );
    });
    final status = await AppUpdater.instance.run(
      manual: true,
      onStatus: (s) {
        if (mounted) setState(() => _update = s);
      },
    );
    // 资源热更只切换热更资源目录，不安装 APK；切换后把内存里的覆盖内容
    // 重新载入，并刷新页面上的资源版本号。
    if (status.phase == UpdatePhase.ready ||
        status.phase == UpdatePhase.upToDate) {
      await reloadHotResources();
    }
    if (!mounted) return;
    setState(() {
      _update = status;
      _checking = false;
    });
    await _loadVersions();
    if (status.codeUpdateAvailable && status.manifest != null && mounted) {
      await showCodeUpdateDialog(context, status.manifest!);
    }
  }

  void _openAccount() {
    final state = AppScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AccountSheet(state: state),
    );
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: const TextStyle(fontFamily: MjFont.sans, fontSize: 12.5),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final name = user?.displayName ?? '未登录';
    final initial = user == null
        ? '◈'
        : (name.isEmpty ? '我' : name.characters.first);

    return MjPageShell(
      title: '我的',
      subtitle: 'ACCOUNT · DEVICE · LEDGER',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 账户折子：核心数据卡（淡金液态玻璃）──────────────────
          MjGlassPanel(
            radius: 28,
            padding: const EdgeInsets.all(MjGrid.s4),
            tinted: true,
            tint: MjColors.goldBright,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: MjColors.goldLine.withValues(alpha: 0.1),
                        border: Border.all(
                          color: MjColors.goldLine.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 20,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                    const SizedBox(width: MjGrid.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 17,
                              color: MjColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user?.email ?? '登录后可同步积分与解读记录',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 10.5,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: MjGrid.s2),
                    GestureDetector(
                      onTap: user == null
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const AuthPage(),
                              ),
                            )
                          : _openAccount,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          user == null ? '登录 / 注册' : '账户面板',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 10.5,
                            color: MjColors.goldBright,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MjGrid.s5),
                Text(
                  user == null ? '登录可见' : '${state.points}',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: user == null ? 26 : 38,
                    height: 1.05,
                    letterSpacing: -0.5,
                    color: user == null
                        ? MjColors.textMuted
                        : MjColors.goldBright,
                    fontFeatures: MjFont.tabularNums,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '积分余额 / POINTS',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 8.5,
                    letterSpacing: 2,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s3),
                GestureDetector(
                  onTap: user == null
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AuthPage()),
                        )
                      : _openAccount,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: MjColors.goldLine.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(MjRadius.inner),
                      border: Border.all(
                        color: MjColors.goldLine.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      '每日签到 / 流水',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        letterSpacing: 1,
                        color: MjColors.goldLine,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          // ── 本地优先说明：玉青淡彩玻璃 ────────────────────────────
          MjGlassPanel(
            radius: 24,
            padding: const EdgeInsets.all(MjGrid.s4),
            tinted: true,
            tint: MjColors.liquidJade,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LOCAL FIRST / 本地优先',
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 9,
                    letterSpacing: 2,
                    color: MjColors.goldLine,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '盘在手机里算。',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 19,
                    letterSpacing: 1,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '出生资料不上传服务器；排盘、本地解读与人生 K 线都在设备内完成。'
                  '只有 AI 解读与资料检索需要联网。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.8,
                    color: MjColors.textSecondary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                GestureDetector(
                  onTap: widget.onOpenKnowledge,
                  child: Row(
                    children: [
                      Text(
                        '进入资料总目',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.goldBright,
                        ),
                      ),
                      Spacer(),
                      Text('→', style: TextStyle(color: MjColors.goldLine)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 快捷入口 ──────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _Quick(
                  title: '软件与更新',
                  note: '开屏自动检查资源热更与安装包版本；有新版本会弹窗提示',
                  onTap: () => _openUpdateSheet(context),
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              Expanded(
                child: _Quick(
                  title: '系统画质 · 帧率',
                  note: '按手机系统、芯片与屏幕自动适配，也可手动覆盖',
                  onTap: () => _openPerfSheet(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Row(
            children: [
              Expanded(
                child: _Quick(
                  title: '液态玻璃 · 外观',
                  note: '墨金玻璃、色散、弹性与统一圆角',
                  onTap: () => _openGlassSheet(context),
                ),
              ),
              const SizedBox(width: MjGrid.s2),
              Expanded(
                child: _Quick(
                  title: '知识库',
                  note: '十四主星、古籍原典与术数专题资料',
                  onTap: widget.onOpenKnowledge,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Row(
            children: [
              Expanded(
                child: _Quick(
                  title: '音乐 · 搜索与播放',
                  note: '搜歌、换址、在线播放；也可点右下角 ♪ 徽标展开播放器',
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const MusicPage())),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Row(
            children: [
              Expanded(
                child: _Quick(
                  title: 'AI 解读历史',
                  note: '本机保存的解读记录 · 点开回看全文，可单条删除',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AiHistoryPage()),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s5),

          // ── 界面颜色风格：整体切换，仅保存本机 ────────────────────
          MjPaperCard(
            padding: const EdgeInsets.all(MjGrid.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        color: MjColors.goldLine.withValues(alpha: 0.10),
                        border: Border.all(
                          color: MjColors.goldLine.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        Icons.contrast_rounded,
                        size: 15,
                        color: MjColors.goldBright,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      '界面颜色风格',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 16,
                        letterSpacing: 0.8,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'APP THEME · 仅本机',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 8,
                        letterSpacing: 1.2,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '切换后整个应用立即换色，并停留在「我的」；选择只保存在本机。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    height: 1.65,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s3),
                Row(
                  children: [
                    Expanded(
                      child: _ThemeStyleOption(
                        key: const ValueKey('theme-option-ink'),
                        style: MjThemeStyle.ink,
                        active: state.themeStyle == MjThemeStyle.ink,
                        onTap: () => state.setThemeStyle(MjThemeStyle.ink),
                      ),
                    ),
                    const SizedBox(width: MjGrid.s2),
                    Expanded(
                      child: _ThemeStyleOption(
                        key: const ValueKey('theme-option-light'),
                        style: MjThemeStyle.light,
                        active: state.themeStyle == MjThemeStyle.light,
                        onTap: () => state.setThemeStyle(MjThemeStyle.light),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 离线资源与应用内更新 ──────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '离线资源与应用内更新',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 17,
                  letterSpacing: 1,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                'PACK · HOT UPDATE',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 8,
                  letterSpacing: 1.4,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          MjGlassPanel(
            radius: 24,
            padding: const EdgeInsets.all(MjGrid.s4),
            tinted: true,
            tint: MjColors.liquidCopper,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _VersionCell(
                      '安装包',
                      _codeVersion.isEmpty ? '—' : 'v$_codeVersion',
                    ),
                    const SizedBox(width: MjGrid.s4),
                    _VersionCell(
                      '资源版本',
                      _resourceVersion.isEmpty ? '内置资源' : _resourceVersion,
                    ),
                  ],
                ),
                const SizedBox(height: MjGrid.s2),
                const MjHairLine(opacity: 0.14),
                const SizedBox(height: MjGrid.s2),
                Text(
                  _update == null
                      ? '资源包与页面热更不占安装包体积；检查失败不影响本地排盘。'
                      : _update!.message,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    height: 1.7,
                    color: _update?.phase == UpdatePhase.failed
                        ? MjColors.error
                        : MjColors.textMuted,
                  ),
                ),
                if (_checking) ...[
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: (_update?.progress ?? 0) == 0
                        ? null
                        : _update?.progress,
                    minHeight: 2,
                    backgroundColor: MjColors.goldLine.withValues(alpha: 0.12),
                    valueColor: AlwaysStoppedAnimation(MjColors.goldLine),
                  ),
                ],
                const SizedBox(height: MjGrid.s2),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: _checking ? null : _checkUpdate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MjRadius.pill),
                        border: Border.all(
                          color: MjColors.goldLine.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        _checking ? '检查中…' : '检查更新',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10.5,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 条款 / 隐私 / 退出 ────────────────────────────────────
          MjPaperCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (MojingHotUpdate.instance?.controller != null)
                  _LedgerRow(
                    label: '资源版本与更新设置',
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ResourceVersionPage(
                            controller: MojingHotUpdate.instance!.controller!,
                            onResourcesChanged: () async {
                              await reloadHotResources();
                              await _loadVersions();
                            },
                          ),
                        ),
                      );
                      _loadVersions();
                    },
                  ),
                _LedgerRow(
                  label: '服务条款',
                  onTap: () => _showLegal(context, terms: true),
                ),
                _LedgerRow(
                  label: '隐私政策',
                  onTap: () => _showLegal(context, terms: false),
                ),
                if (user != null)
                  _LedgerRow(
                    label: '退出登录',
                    onTap: () async {
                      await state.logout();
                      if (context.mounted) _toast('已退出登录');
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 联系我们 ──────────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '联系我们',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 17,
                  letterSpacing: 1,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                'CONTACT',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 8,
                  letterSpacing: 1.4,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          MjPaperCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _ContactRow(label: '客服邮箱', value: kSupportEmail),
                _ContactRow(label: '官方 QQ', value: kSupportQq),
                _ContactRow(label: 'QQ 群', value: kSupportQqGroup),
                _ContactRow(
                  label: '官方网站',
                  value: kOfficialSite,
                  copyValue: 'https://$kOfficialSite',
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          Text(
            '内容仅供传统文化研究与娱乐参考，不构成医疗、投资、法律或重大决策建议。'
            '当前客户端 ${_codeVersion.isEmpty ? 'V$kAppVersion' : 'V$_codeVersion'} · 墨荆 MOJING。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 9.5,
              height: 1.85,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s8),
        ],
      ),
    );
  }

  // ── 弹层 ──────────────────────────────────────────────────────────

  void _openUpdateSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetCtx).size.height * 0.82,
        ),
        child: _Sheet(
          title: '软件与更新',
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SheetRow(
                      '安装包版本',
                      _codeVersion.isEmpty ? '—' : 'v$_codeVersion',
                    ),
                    _SheetRow(
                      '资源版本',
                      _resourceVersion.isEmpty ? '内置资源' : _resourceVersion,
                    ),
                    const _SheetRow('更新方式', '资源热更 · 新安装包跳转系统浏览器下载'),
                    const SizedBox(height: MjGrid.s3),
                    Text(
                      '点击「立即检查」后，如有新资源会在后台下载、校验并原子切换；'
                      '如有新版本安装包会弹窗提示，点击后跳转系统默认浏览器下载，'
                      '不在应用内强制下载或安装，覆盖安装保留原有数据。',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        height: 1.85,
                        color: MjColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: MjGrid.s4),
                    MjPillButton(
                      label: _checking ? '检查中…' : '立即检查',
                      expand: true,
                      filled: true,
                      onPressed: _checking
                          ? null
                          : () async {
                              Navigator.of(context).pop();
                              await _checkUpdate();
                              if (mounted) {
                                _toast(_update?.message ?? '检查完成');
                              }
                            },
                    ),
                    const SizedBox(height: MjGrid.s6),
                    Text(
                      '更新日志',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 16,
                        letterSpacing: 1,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: MjGrid.s3),
                    for (final entry in kChangelog)
                      _ChangelogCard(entry: entry),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openPerfSheet(BuildContext context) {
    final state = AppScope.of(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final p = state.profile;
            final tier = state.perfTier;
            final detected = p?.tier;
            final auto = state.perfOverride == 'auto';
            final perf = state.perfFlags;
            final fxNow = kNoEffectsBuild
                ? '32 位无特效版 · 特效已关闭'
                : (perf.hasAutoEffect
                    ? '检测${perf.detectedTier!.label} → 画质${tier.label} · '
                          '${perf.glassFxEnabled ? '特效${perf.effectTier.label}（生效 ${(perf.effectiveStrength * 100).round()}%）' : '特效已关闭'}'
                    : (auto ? '未读取到机型，按回退档位' : '手动档位 ${tier.label}'));
            final qualityNow =
                '当前：${tier.label}'
                '${auto ? (detected != null && detected != tier ? '（自动，检测${detected.label} → ${tier.label}）' : '（自动）') : '（手动）'}';
            final fpsNow =
                '当前：${fpsLabel(state.fps)}${state.fpsOverride == -1 ? '（自动）' : '（手动）'}';
            return _FullPanel(
              title: '系统画质 · 帧率',
              children: [
                if (kNoEffectsBuild)
                  const _SheetNote('当前为 32 位无特效版：液态玻璃、沉浸光感、模糊、阴影与动效已在构建时关闭，以下画质选项不会重新开启特效。'),
                Text(
                  p?.line ?? '正在读取本机信息…',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11.5,
                    height: 1.7,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s3),
                _SheetRow(
                  '设备',
                  p == null ? '—' : (p.kind == 'tablet' ? '平板 / 触屏' : '手机'),
                ),
                if (p != null && p.model.isNotEmpty) _SheetRow('型号', p.model),
                _SheetRow(
                  '系统 / 版本',
                  p == null ? '—' : '${p.osName} ${p.osVersion}',
                ),
                _SheetRow('CPU', p == null ? '—' : '${p.cores} 核'),
                _SheetRow('屏幕', p?.screenText ?? '—'),
                _SheetRow('排版', kScreenModeLabel[p?.screenMode] ?? '—'),
                _SheetRow(
                  '刷新率',
                  p == null ? '未公开' : '约 ${p.refreshHz.round()}Hz',
                ),
                _SheetRow('识别评分', p == null ? '—' : '${p.score} / 100'),
                _SheetRow('自动特效', fxNow),
                const SizedBox(height: MjGrid.s3),
                const _SheetNote(
                  '只存本机、不上传：手动选择会覆盖自动并记住；服务器不接收、不进日志。'
                  '每台手机各存各的，互不影响。',
                ),
                _SheetSection('画质', qualityNow),
                _OptionGrid(
                  children: [
                    _PerfOption(
                      label: '自动',
                      desc: '识别手机参数：画质降三档，关闭模糊/动画/柔光',
                      active: auto,
                      onTap: () => state.setPerfOverride('auto'),
                    ),
                    for (final t in PerfTier.values)
                      _PerfOption(
                        label: t.label,
                        desc: t.desc,
                        active: state.perfOverride == t.name,
                        onTap: () => state.setPerfOverride(t.name),
                      ),
                  ],
                ),
                _SheetSection('帧率上限', fpsNow),
                _OptionGrid(
                  children: [
                    for (final o in kFpsOptions)
                      _PerfOption(
                        label: o.$2,
                        desc: o.$3,
                        active: state.fpsOverride == o.$1,
                        onTap: () => state.setFpsOverride(o.$1),
                      ),
                  ],
                ),
                const SizedBox(height: MjGrid.s3),
                const _SheetNote(
                  '自动模式：在检测档位基础上降三档（高→极低，中/低→超低），并关闭模糊、动画、柔光与按压变形以省电。'
                  '特效自动适配会跟随降档后的画质档位再降一档，绝不会把已关闭的特效重新打开。'
                  '需要毛玻璃与光效，请手动选择中画质或高画质，手动选择优先于自动；帧率默认 60 帧，只作用于应用内动画。',
                ),
                const SizedBox(height: MjGrid.s4),
                MjPillButton(
                  label: '自动再优化一次',
                  expand: true,
                  filled: false,
                  onPressed: state.autoOptimize,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _openGlassSheet(BuildContext context) {
    final state = AppScope.of(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final g = state.glass;
            final perf = state.perfFlags;
            final effPct = (perf.effectiveStrength * 100).round();
            return _FullPanel(
              title: '液态玻璃 · 外观',
              children: [
                if (kNoEffectsBuild)
                  const _SheetNote('当前为 32 位无特效版：液态玻璃与沉浸光感特效已在构建时固定关闭。'),
                const _SheetNote('墨金玻璃全特效：实时模糊、镜面高光、色散描边、折射光带与底部内阴影；仅保存在本机。'),
                Padding(
                  padding: const EdgeInsets.only(top: MjGrid.s3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '自动适配特效（随画质档位降档）',
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 13,
                                color: MjColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              g.autoAdapt
                                  ? (perf.hasAutoEffect
                                        ? (perf.glassFxEnabled
                                              ? '自动画质 · 检测${perf.detectedTier!.label} → ${perf.tier.label} · 特效${perf.effectTier.label} $effPct%'
                                              : '自动画质 · 检测${perf.detectedTier!.label} → ${perf.tier.label} · 特效已关闭')
                                        : '按当前档位自动决定全特效强度 · 当前生效 $effPct%')
                                  : (perf.glassFxEnabled
                                        ? '手动强度 · 当前生效 $effPct%'
                                        : '低画质档已关闭特效 · 当前生效 0%'),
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
                      Switch(
                        value: g.autoAdapt,
                        activeTrackColor: MjColors.goldLine,
                        activeThumbColor: MjColors.inkDeepest,
                        onChanged: (v) =>
                            state.setGlass(g.copyWith(autoAdapt: v)),
                      ),
                    ],
                  ),
                ),
                _GlassSlider(
                  label: '全特效强度',
                  value: g.autoAdapt ? perf.effectiveStrength : g.strength,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  text: g.autoAdapt
                      ? (perf.hasAutoEffect
                            ? '自动·${perf.effectTier.label} · $effPct%'
                            : '自动 · $effPct%')
                      : '${(g.strength * 100).round()}%',
                  onChanged: (v) =>
                      state.setGlass(g.copyWith(strength: v, autoAdapt: false)),
                ),
                _GlassSlider(
                  label: '玻璃不透明度',
                  value: g.opacity,
                  min: 0.5,
                  max: 1,
                  divisions: 50,
                  text: g.opacity.toStringAsFixed(2),
                  onChanged: (v) => state.setGlass(g.copyWith(opacity: v)),
                ),
                _GlassSlider(
                  label: '色散强度',
                  value: g.dispersion,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  text: g.dispersion.toStringAsFixed(2),
                  onChanged: (v) => state.setGlass(g.copyWith(dispersion: v)),
                ),
                _GlassSlider(
                  label: '弹性强度',
                  value: g.elasticity,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  text: g.elasticity.toStringAsFixed(2),
                  onChanged: (v) => state.setGlass(g.copyWith(elasticity: v)),
                ),
                _GlassSlider(
                  label: '统一圆角',
                  value: g.radius,
                  min: 8,
                  max: 36,
                  divisions: 28,
                  text: '${g.radius.round()}px',
                  onChanged: (v) => state.setGlass(g.copyWith(radius: v)),
                ),
                const SizedBox(height: MjGrid.s4),
                MjPillButton(
                  label: '恢复默认（自动适配 / 强度 80% / 85% / 60% / 70% / 24px）',
                  expand: true,
                  filled: false,
                  onPressed: () => state.setGlass(GlassSettings.defaults),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showLegal(BuildContext context, {required bool terms}) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          terms ? '服务条款' : '隐私政策',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 18,
            color: MjColors.textPrimary,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            terms ? kTermsOfService : kPrivacyPolicy,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.9,
              color: MjColors.textSecondary,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('知道了', style: TextStyle(color: MjColors.goldLine)),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// 小组件
// ===========================================================================

class _ThemeStyleOption extends StatelessWidget {
  const _ThemeStyleOption({
    super.key,
    required this.style,
    required this.active,
    required this.onTap,
  });

  final MjThemeStyle style;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLight = style == MjThemeStyle.light;
    final previewTop = isLight
        ? const Color(0xFFF2F4F4)
        : const Color(0xFF1C150E);
    final previewBottom = isLight
        ? const Color(0xFFE2E6E7)
        : const Color(0xFF0B0704);
    final previewLine = isLight
        ? const Color(0xFF1B1F24)
        : const Color(0xFFE4C47F);
    final previewSoft = isLight
        ? const Color(0xFFA9B0B5)
        : const Color(0x99F5E7C8);
    final previewCard = isLight
        ? const Color(0xFFFBFCFC)
        : const Color(0x33FFFFFF);

    return Semantics(
      button: true,
      selected: active,
      label: '${style.label}${active ? '，当前使用' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: MjMotion.micro,
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: active
                ? MjColors.goldLine.withValues(alpha: isLight ? 0.14 : 0.10)
                : MjColors.inkDeepest.withValues(alpha: 0.12),
            border: Border.all(
              color: active
                  ? MjColors.goldBright.withValues(alpha: 0.85)
                  : MjColors.goldLine.withValues(alpha: 0.35),
              width: active ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 缩略预览：各自的背景、卡片与文字色，一眼可分
              Container(
                height: 62,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [previewTop, previewBottom],
                  ),
                  border: Border.all(
                    color: isLight
                        ? const Color(0x33636B73)
                        : const Color(0x33F5E7C8),
                  ),
                ),
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: previewLine, width: 1.2),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              color: previewLine,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(7),
                          color: previewCard,
                          border: Border.all(
                            color: isLight
                                ? const Color(0x29636B73)
                                : const Color(0x26F5E7C8),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 42,
                              height: 2.5,
                              color: previewSoft,
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 26,
                              height: 2.5,
                              color: previewSoft.withValues(alpha: 0.6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      style.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 13.5,
                        letterSpacing: 0.4,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active
                          ? MjColors.goldBright
                          : MjColors.goldLine.withValues(alpha: 0.16),
                      border: Border.all(
                        color: active
                            ? MjColors.goldBright
                            : MjColors.goldLine.withValues(alpha: 0.4),
                      ),
                    ),
                    child: active
                        ? Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: MjColors.isLight
                                ? const Color(0xFFFFFFFF)
                                : MjColors.textOnGold,
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                style.note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 9.5,
                  height: 1.5,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                active ? '当前使用' : '点击切换',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 9,
                  letterSpacing: 0.4,
                  color: active ? MjColors.goldBright : MjColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.title, required this.note, required this.onTap});

  final String title;
  final String note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MjGlassPanel(
      radius: 20,
      padding: const EdgeInsets.all(MjGrid.s3),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: MjColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '→',
                  style: TextStyle(color: MjColors.goldLine, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              note,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 9.5,
                height: 1.6,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VersionCell extends StatelessWidget {
  const _VersionCell(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 9,
            letterSpacing: 1,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontFamily: MjFont.mono,
            fontSize: 12,
            color: MjColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                color: MjColors.textSecondary,
              ),
            ),
            const Spacer(),
            Text('→', style: TextStyle(color: MjColors.goldLine)),
          ],
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.label, required this.value, this.copyValue});

  final String label;
  final String value;
  final String? copyValue;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: copyValue ?? value));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已复制 $label：$value'),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12.5,
                color: MjColors.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 11.5,
                  color: MjColors.goldBright,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.copy_rounded, size: 12, color: MjColors.goldLine),
          ],
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return MjGlassSheet(
      padding: const EdgeInsets.fromLTRB(
        MjGrid.s5,
        MjGrid.s3,
        MjGrid.s5,
        MjGrid.s4,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 34,
                height: 3,
                margin: const EdgeInsets.only(bottom: MjGrid.s3),
                decoration: BoxDecoration(
                  color: MjColors.goldLine.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 20,
                letterSpacing: 1,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: MjGrid.s4),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: 11,
              color: MjColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// 账户面板（签到 / 流水 / 充值）
// ===========================================================================

class _AccountSheet extends StatefulWidget {
  const _AccountSheet({required this.state});

  final AppState state;

  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  static const AuthApi _auth = AuthApi();

  bool _loading = true;
  bool _checkingIn = false;
  String? _error;
  String? _notice;
  List<MjPointTx> _ledger = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = widget.state.token;
    if (token == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _auth.ledger(token, limit: 12);
      await widget.state.refreshUser();
      if (!mounted) return;
      setState(() {
        _ledger = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '积分流水加载失败：$e';
        _loading = false;
      });
    }
  }

  Future<void> _checkIn() async {
    final token = widget.state.token;
    if (token == null || _checkingIn) return;
    setState(() {
      _checkingIn = true;
      _error = null;
      _notice = null;
    });
    try {
      final res = await _auth.checkIn(token);
      await widget.state.refreshUser();
      if (!mounted) return;
      setState(() {
        _notice = '签到成功，+${res.amount} 积分，当前 ${res.balance} 分。';
        _checkingIn = false;
      });
      await _load();
    } catch (e) {
      final msg = e.toString();
      if (!mounted) return;
      setState(() {
        _notice = msg.contains('409') || msg.contains('已签到')
            ? '今天已经签到过了，明天再来。'
            : '签到失败：$msg';
        _checkingIn = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.state.user;
    return SizedBox(
      width: double.infinity,
      height: MediaQuery.of(context).size.height * 0.78,
      child: MjGlassSheet(
        padding: EdgeInsets.zero,
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MjGrid.s5,
                  MjGrid.s3,
                  MjGrid.s5,
                  MjGrid.s3,
                ),
                child: Row(
                  children: [
                    Text(
                      '账户面板',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 20,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Icon(
                        Icons.close,
                        size: 18,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const MjHairLine(opacity: 0.14),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    MjGrid.s5,
                    MjGrid.s4,
                    MjGrid.s5,
                    MjGrid.s6,
                  ),
                  children: [
                    Text(
                      user?.displayName ?? '未登录',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 18,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user?.email ?? '登录后可签到、查看积分流水',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: MjColors.textMuted,
                      ),
                    ),
                    if (user != null) ...[
                      const SizedBox(height: MjGrid.s2),
                      Row(
                        children: [
                          Icon(
                            (widget.state.rewards?.emailVerified ?? false)
                                ? Icons.verified_rounded
                                : Icons.mark_email_unread_outlined,
                            size: 14,
                            color:
                                (widget.state.rewards?.emailVerified ?? false)
                                ? MjColors.jade
                                : MjColors.goldLine,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            (widget.state.rewards?.emailVerified ?? false)
                                ? '邮箱已验证 · AI 解读享 9 折'
                                : '邮箱未验证 · 点右侧验证码验证享 9 折',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11,
                              color:
                                  (widget.state.rewards?.emailVerified ?? false)
                                  ? MjColors.jade
                                  : MjColors.goldLine,
                            ),
                          ),
                          if (!(widget.state.rewards?.emailVerified ??
                              false)) ...[
                            const Spacer(),
                            GestureDetector(
                              onTap: () async {
                                final ok = await Navigator.of(context)
                                    .push<bool>(
                                      MaterialPageRoute(
                                        builder: (_) => EmailVerifyPage(
                                          email: user.email.isEmpty
                                              ? ''
                                              : user.email,
                                        ),
                                      ),
                                    );
                                if (!mounted) return;
                                await widget.state.refreshUser();
                                if (!mounted) return;
                                if (ok == true) {
                                  setState(() {
                                    _notice = '邮箱验证成功，AI 解读已享 9 折。';
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: MjColors.goldLine.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: MjColors.goldBright, width: 0.8),
                                ),
                                child: Text(
                                  '邮箱验证码验证 →',
                                  style: TextStyle(
                                    fontFamily: MjFont.sans,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: MjColors.goldBright,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: MjGrid.s4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${widget.state.points}',
                          style: TextStyle(
                            fontFamily: MjFont.mono,
                            fontSize: 32,
                            height: 1,
                            color: MjColors.goldBright,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: EdgeInsets.only(bottom: 3),
                          child: Text(
                            '积分',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PurchasePage(),
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                MjRadius.pill,
                              ),
                              border: Border.all(
                                color: MjColors.goldLine.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                            ),
                            child: Text(
                              '充值',
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 11,
                                color: MjColors.goldBright,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (widget.state.rewards != null) ...[
                      const SizedBox(height: MjGrid.s3),
                      _PricingBlock(rewards: widget.state.rewards!),
                    ],
                    const SizedBox(height: MjGrid.s3),
                    MjPillButton(
                      label: _checkingIn ? '签到中…' : '每日签到',
                      expand: true,
                      filled: true,
                      onPressed: user == null || _checkingIn ? null : _checkIn,
                    ),
                    if (_notice != null) ...[
                      const SizedBox(height: MjGrid.s2),
                      Text(
                        _notice!,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.7,
                          color: MjColors.jade,
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: MjGrid.s2),
                      Text(
                        _error!,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.7,
                          color: MjColors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: MjGrid.s5),
                    Text(
                      '最近积分流水',
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 9,
                        letterSpacing: 1.6,
                        color: MjColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: MjGrid.s2),
                    if (_loading)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: MjGrid.s6),
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.6,
                              color: MjColors.goldLine,
                            ),
                          ),
                        ),
                      )
                    else if (_ledger.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: MjGrid.s4),
                        child: Text(
                          '还没有流水。签到或做一次 AI 解读后会显示在这里。',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            height: 1.8,
                            color: MjColors.textMuted,
                          ),
                        ),
                      )
                    else
                      for (final tx in _ledger)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: MjColors.goldLine.withValues(
                                  alpha: 0.12,
                                ),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.label,
                                      style: TextStyle(
                                        fontFamily: MjFont.sans,
                                        fontSize: 12,
                                        color: MjColors.textPrimary,
                                      ),
                                    ),
                                    if (tx.createdAt != null ||
                                        tx.balance != null)
                                      Text(
                                        [
                                          if (tx.createdAt != null)
                                            _fmtDate(tx.createdAt!),
                                          if (tx.balance != null)
                                            '余额 ${tx.balance}',
                                        ].join(' · '),
                                        style: TextStyle(
                                          fontFamily: MjFont.sans,
                                          fontSize: 10,
                                          color: MjColors.textMuted,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                '${tx.amount > 0 ? '+' : ''}${tx.amount}',
                                style: TextStyle(
                                  fontFamily: MjFont.mono,
                                  fontSize: 13,
                                  color: tx.amount >= 0
                                      ? MjColors.jade
                                      : MjColors.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _fmtDate(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}';
  }
}

/// 更新日志卡片（版本号 + 日期 + 更新要点）
class _ChangelogCard extends StatelessWidget {
  const _ChangelogCard({required this.entry});

  final MjChangelogEntry entry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: MjGrid.s3),
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        color: MjColors.inkCard.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'v${entry.version}',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 15,
                  color: MjColors.goldBright,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Text(
                entry.date,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in entry.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      '·',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1,
                        color: MjColors.goldLine,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        height: 1.65,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 说明条（虚线框，与网页端 DevicePerfSetting 的口径条同构）
class _SheetNote extends StatelessWidget {
  const _SheetNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 11.5,
          height: 1.8,
          color: MjColors.textMuted,
        ),
      ),
    );
  }
}

/// 小节标题 + 当前值
class _SheetSection extends StatelessWidget {
  const _SheetSection(this.title, this.now);

  final String title;
  final String now;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s4, bottom: MjGrid.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            title,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              letterSpacing: 1,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(width: MjGrid.s2),
          Expanded(
            child: Text(
              now,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 画质 / 帧率选项卡
class _PerfOption extends StatelessWidget {
  const _PerfOption({
    required this.label,
    required this.desc,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String desc;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.25),
          ),
          color: active
              ? MjColors.goldLine.withValues(alpha: 0.10)
              : Colors.transparent,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                letterSpacing: 0.6,
                color: active ? MjColors.goldBright : MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              desc,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 10.5,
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

/// 液态玻璃滑杆（标签 + 当前值 + 滑条）
class _GlassSlider extends StatelessWidget {
  const _GlassSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.text,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String text;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
              Text(
                text,
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 11,
                  color: MjColors.textPrimary,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: MjColors.goldBright,
              inactiveTrackColor: MjColors.goldLine.withValues(alpha: 0.2),
              thumbColor: MjColors.goldBright,
              overlayColor: MjColors.goldBright.withValues(alpha: 0.12),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// 铺满整屏的设置面板（用户要求：点开后要铺满，不要半屏抽屉）
class _FullPanel extends StatelessWidget {
  const _FullPanel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MjColors.inkBase,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MjGrid.s5,
                MjGrid.s4,
                MjGrid.s3,
                MjGrid.s3,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 20,
                        letterSpacing: 1,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      Icons.close,
                      size: 22,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  MjGrid.s5,
                  0,
                  MjGrid.s5,
                  MjGrid.s8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 选项卡两列铺满：每行两张等宽卡，最后一行不足两张时留空位
class _OptionGrid extends StatelessWidget {
  const _OptionGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      final hasNext = i + 2 < children.length;
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: hasNext ? MjGrid.s2 : 0),
          // 滚动容器里高度无界，stretch 必须先由 IntrinsicHeight 定高，
          // 否则整行塌成 0 高、后面的区块全部不渲染
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: children[i]),
                const SizedBox(width: MjGrid.s2),
                Expanded(
                  child: i + 1 < children.length
                      ? children[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

/// 积分定价与消耗（数据来自服务器 /rewards 汇总，不写死在界面里）。
class _PricingBlock extends StatelessWidget {
  const _PricingBlock({required this.rewards});

  final MjRewards rewards;

  static String _n(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final r = rewards;
    final rows = <(String, String)>[
      ('排盘 · 盘面', '${_n(r.chart)} 分'),
      ('本地解读', '免费'),
      ('快速解读', '${_n(r.quick)} 分'),
      ('完整解读', '${_n(r.full)} 分'),
      (
        '紫微斗数',
        '×${_n(r.ziweiSurcharge)} ｜ 排盘 ${_n(r.ziweiChart)} · 快速 ${_n(r.ziweiQuick)} · 完整 ${_n(r.ziweiFull)}',
      ),
      (
        '双人合盘',
        '×${_n(r.hemingSurcharge)} ｜ 排盘 ${_n(r.hemingChart)} · 快速 ${_n(r.hemingQuick)} · 完整 ${_n(r.hemingFull)}',
      ),
      ('邮箱已验证', '${_n(r.discountRate * 10)} 折'),
      ('每日签到', '+${_n(r.checkinPoints)} 分'),
      ('邀请好友', '+${_n(r.referralBonus)} 分'),
      (
        '音乐下载',
        '${_n(r.musicDownloadCost)} 分/首 ｜ 每日 ${r.musicDownloadDailyLimit} 首（今日 ${r.musicDownloadsToday}）',
      ),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.outer),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '积分定价与消耗',
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: 9,
              letterSpacing: 1.6,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 84,
                    child: Text(
                      row.$1,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
