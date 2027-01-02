/// 我的 —— 对齐网页端 `/me`：账户、积分、设备画质、软件与更新、离线资源包。
///
/// 版式与网页端同一结构：
///   账户折子（passbook）+ 本地优先说明 → 四个快捷入口 → 离线资源与应用内更新
///   → 条款 / 隐私 / 退出 → 免责声明。
///
/// 这里不重复排盘逻辑，也不上传出生资料；只有登录、签到、积分流水与检查更新联网。
library;

import 'dart:async';

import '../ui_kit.dart';
import 'package:flutter/services.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart'
    show MojingHotUpdate, ResourceVersionPage;

import '../app_flavor.dart';
import '../app_version.dart';
import '../data/changelog.dart';
import '../data/legal_docs.dart';
import '../design/tokens.dart';
import '../engine/types.dart';
import '../engine/personal_almanac.dart';
import '../state/remote_config.dart';
import '../remote/api_client.dart' show MjHttp, MjApiException;
import '../remote/auth_api.dart' show AuthApi, MjPointTx, MjRewards, MjUser, fmtPoints;
import '../state/app_state.dart';
import '../state/l10n.dart';
import '../state/cache_manager.dart';
import '../state/perf.dart';
import '../update/app_updater.dart';
import '../update/code_update_dialog.dart';
import '../update/hot_resource_reload.dart';
import '../widgets/ink_paper.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/page_shell.dart';
import '../widgets/remote_announcements.dart';
import '../widgets/session_expired_banner.dart';
import '../widgets/surface.dart';
import 'auth_page.dart';
import 'email_verify_page.dart';
import 'purchase_page.dart';
import 'model_group_purchase_page.dart';
import 'membership_page.dart';
import 'music_page.dart';
import 'my_chart_page.dart';
import 'ai_history_page.dart';
import '../state/copy_text.dart';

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
  int _cacheBytes = 0;
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    _loadVersions();
    _loadCacheSize();
  }

  Future<void> _loadCacheSize() async {
    final bytes = await MjCacheManager.measureCacheBytes();
    if (!mounted) return;
    setState(() => _cacheBytes = bytes);
  }

  Future<void> _confirmClearCache() async {
    if (_clearingCache) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.inkRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MjRadius.outer),
          side: BorderSide(color: MjColors.goldLine.withValues(alpha: 0.25)),
        ),
        title: Text(
          '清理本机缓存',
          style: TextStyle(
            fontFamily: MjFont.serif,
            color: MjColors.textPrimary,
          ),
        ),
        content: Text(
          '当前可清理缓存约 ${MjCacheManager.formatBytes(_cacheBytes)}。\n'
          '将安全清理临时文件与图片、黄历、典籍等可重建缓存；\n'
          '登录态、VIP / SVIP 会员信息（以服务器为准）、已排命盘记录与主题设置都会完整保留。',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            height: 1.65,
            color: MjColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('取消', style: TextStyle(color: MjColors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              '确认清理',
              style: TextStyle(
                color: MjColors.goldBright,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _clearingCache = true);
    final freed = await MjCacheManager.clearCache();
    final remain = await MjCacheManager.measureCacheBytes();
    if (!mounted) return;
    // 清理后立即向服务器复核会员状态，确保 VIP / SVIP 标识不会因本机缓存被误清。
    unawaited(AppScope.read(context).refreshUser());
    setState(() {
      _cacheBytes = remain;
      _clearingCache = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          freed > 0
              ? '缓存已清理，释放 ${MjCacheManager.formatBytes(freed)}'
              : '缓存已清理完毕',
        ),
      ),
    );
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
      subtitle: '账户 · 主题 · 设置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SessionExpiredBanner(
            onRelogin: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AuthPage(),
                ),
              );
            },
          ),
          // ── 账户折子：核心数据卡（纸感主卡）──────────────────
          _AccountCard(
            user: user,
            name: name,
            initial: initial,
            points: state.points,
            onOpenAccount: _openAccount,
          ),
          const SizedBox(height: MjGrid.s3),
          const _RechargeCard(),
          const SizedBox(height: MjGrid.s3),
          const _ModelGroupCard(),
          const SizedBox(height: MjGrid.s3),
          const _InterpretLevelCard(),
          const SizedBox(height: MjGrid.s3),
          const _MembershipCard(),
          const SizedBox(height: MjGrid.s3),
          const _RedeemCodeCard(),
          const SizedBox(height: MjGrid.s3),
          const _MyChartCard(),
          const SizedBox(height: MjGrid.s3),
          const MjRemoteAnnouncements(placement: 'profile'),
          const SizedBox(height: MjGrid.s4),

          // ── 快捷入口（按使用场景清晰分组） ─────────────────────────
          _QuickEntries(
            onOpenUpdate: () => _openUpdateSheet(context),
            onOpenGlass: () => _openGlassSheet(context),
            onOpenKnowledge: widget.onOpenKnowledge,
            onOpenTheme: () => _openThemeSheet(context),
            onOpenLanguage: () => _openLanguageSheet(context),
            onOpenReading: () => _openReadingSheet(context),
            glassFxLevelLabel: state.glassFxSummaryLabel,
            themeLabel: state.themeStyle == MjThemeStyle.light ? '宣纸 · 暖白' : '墨韵 · 墨金',
            languageLabel: L10n.isEn ? 'English' : '中文',
            readingLabel: '字号 ${state.readingFontScale}× · ${state.eyeCareMode ? '护眼已开' : '护眼未关'}',
          ),
          const SizedBox(height: MjGrid.s5),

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
                '资源包 · 热更新',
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
          MjInkPaper(
            radius: MjRadius.outer,
            padding: const EdgeInsets.symmetric(
              horizontal: MjGrid.s4,
              vertical: MjGrid.s3,
            ),
            child: InkWell(
              key: const ValueKey('profile-clear-cache'),
              onTap: _clearingCache ? null : _confirmClearCache,
              borderRadius: BorderRadius.circular(MjRadius.inner),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        color: MjColors.goldLine.withValues(alpha: 0.12),
                      ),
                      child: Icon(
                        Icons.cleaning_services_outlined,
                        size: 15,
                        color: MjColors.goldBright,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '清理缓存',
                            style: TextStyle(
                              fontFamily: MjFont.serif,
                              fontSize: 15,
                              color: MjColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '释放图片与临时缓存，保留登录态与排盘记录',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11,
                              color: MjColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _clearingCache
                          ? '清理中…'
                          : MjCacheManager.formatBytes(_cacheBytes),
                      key: const ValueKey('profile-cache-size'),
                      style: TextStyle(
                        fontFamily: MjFont.mono,
                        fontSize: 12,
                        color: MjColors.goldBright,
                        fontFeatures: MjFont.tabularNums,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: MjColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          MjInkPaper(
            radius: MjRadius.outer,
            padding: const EdgeInsets.all(MjGrid.s4),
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
                '联系方式',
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
          ListenableBuilder(
            listenable: RemoteConfigService.instance,
            builder: (context, _) {
              final support = RemoteConfigService.instance.config.support;
              return MjPaperCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _ContactRow(label: '客服邮箱', value: support.email),
                    _ContactRow(label: '官方 QQ', value: support.qq),
                    _ContactRow(label: 'QQ 群', value: support.qqGroup),
                    _ContactRow(
                      label: '官方网站',
                      value: support.website,
                      copyValue: support.websiteUrl,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: MjGrid.s4),

          ListenableBuilder(
            listenable: RemoteConfigService.instance,
            builder: (context, _) => Text(
              '${RemoteConfigService.instance.config.profileFooter}'
              '当前客户端 ${_codeVersion.isEmpty ? 'V$kAppVersion' : 'V$_codeVersion'} · 墨荆。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 9.5,
                height: 1.85,
                color: MjColors.textMuted,
              ),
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
                    ListenableBuilder(
                      listenable: RemoteConfigService.instance,
                      builder: (context, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final entry
                              in RemoteConfigService.instance.config.changelog)
                            _ChangelogCard(entry: entry),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openThemeSheet(BuildContext context) {
    final state = AppScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetCtx).size.height * 0.72),
        child: _Sheet(
          title: '界面颜色',
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: _ThemeStyleCard(state: state),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openLanguageSheet(BuildContext context) {
    final state = AppScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _Sheet(
        title: L10n.t('语言设置', 'Language'),
        children: [
          _LanguageCard(state: state),
        ],
      ),
    );
  }

  void _openReadingSheet(BuildContext context) {
    final state = AppScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetCtx).size.height * 0.8),
        child: _Sheet(
          title: '阅读与交互',
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: _ReadingPrefsCard(state: state),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 画质面板「自动特效」一行的状态文案。
  String _fxStatusText(PerfFlags perf, PerfTier tier, bool auto) {
    if (kNoEffectsBuild) return '32 位无特效版 · 特效已关闭';
    if (perf.hasAutoEffect) {
      final effect = perf.glassFxEnabled
          ? '特效${perf.effectTier.label}（生效 ${(perf.effectiveStrength * 100).round()}%）'
          : '特效已关闭';
      return '检测${perf.detectedTier!.label} → 画质${tier.label} · $effect';
    }
    if (auto) return '未读取到机型，按回退档位';
    return '手动档位 ${tier.label}';
  }

  /// 画质面板「画质」小节的当前值文案。
  String _qualityStatusText(PerfTier tier, PerfTier? detected, bool auto) {
    if (!auto) return '当前：${tier.label}（手动）';
    if (detected != null && detected != tier) {
      return '当前：${tier.label}（自动，检测${detected.label} → ${tier.label}）';
    }
    return '当前：${tier.label}（自动）';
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
            final fxLevels =
                RemoteConfigService.instance.config.glassFx.levels;
            final effLvl = state.effectiveGlassFxLevel;
            final recLvl = state.recommendedGlassFxLevel;
            final autoLvl = state.autoGlassFxLevel;
            final params = state.effectiveGlassFxParams;
            final profile = state.profile;
            return _FullPanel(
              title: '画质与特效',
              children: [
                if (kNoEffectsBuild)
                  const _SheetNote('当前为 32 位轻量版：液态玻璃与光感特效已在构建时固定关闭，以保证老机型流畅。'),
                const _SheetNote(
                  '画质、帧率、毛玻璃模糊与光影动效已合并为一套设置，切换档位会自动同步调整。'
                  '推荐保持「自动（推荐）」：系统会按你的手机性能算出一档，再主动降低一档来保证流畅，并在持续掉帧时温馨提醒。',
                ),
                const SizedBox(height: MjGrid.s4),
                Container(
                  padding: const EdgeInsets.all(MjGrid.s3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.inner),
                    color: MjColors.surfaceSubtle,
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '当前状态',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state.glassFxSummaryLabel,
                        key: const ValueKey('glass-fx-current-label'),
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: MjColors.goldBright,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        MjGlassFxDefaults.levelHint(effLvl),
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.5,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: MjGrid.s4),
                Text(
                  '选择画质与特效档位',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                Wrap(
                  spacing: MjGrid.s2,
                  runSpacing: MjGrid.s2,
                  children: [
                    MjInkCapsule(
                      key: const ValueKey('glass-fx-level-auto'),
                      label: recLvl > autoLvl
                          ? '自动（推荐 · 实用 $autoLvl%）'
                          : '自动（推荐 · $autoLvl%）',
                      active: !state.isGlassFxManual,
                      onTap: () => state.setGlassFxLevel(null),
                    ),
                    for (final lvl in fxLevels)
                      MjInkCapsule(
                        key: ValueKey('glass-fx-level-$lvl'),
                        label: lvl == 0 ? '0%（纯静态）' : '$lvl%',
                        active: state.isGlassFxManual &&
                            state.manualGlassFxLevel == lvl,
                        onTap: () => state.setGlassFxLevel(lvl),
                      ),
                  ],
                ),
                if (state.isGlassFxDowngraded) ...[
                  const SizedBox(height: MjGrid.s3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: MjGrid.s3,
                      vertical: MjGrid.s2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.inner),
                      color: MjColors.goldLine.withValues(alpha: 0.12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '检测到画面掉帧，本次运行已临时降至 $effLvl% 以保持流畅。',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 11.5,
                              color: MjColors.amber,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: state.resetGlassFxDowngrade,
                          child: const Text('恢复原档位'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: MjGrid.s4),
                Text(
                  '当前同步生效的参数',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 14.5,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                _SyncedParamRow(
                  label: '同步画质',
                  value: perf.tier.label,
                ),
                _SyncedParamRow(
                  label: '帧率策略',
                  value: '${fpsLabel(state.fps)} · 实时掉帧监控已开启',
                ),
                _SyncedParamRow(
                  label: '毛玻璃模糊',
                  value: params.blurSigma <= 0.1
                      ? '已关闭（最省电）'
                      : '模糊半径 ${params.blurSigma.toStringAsFixed(0)}',
                ),
                _SyncedParamRow(
                  label: '光影与动画',
                  value: perf.animationsEnabled ? '已开启' : '已关闭（最流畅）',
                ),
                if (profile != null)
                  _SyncedParamRow(
                    label: '本机参考',
                    value: '${profile.line}（推荐 $recLvl%）',
                  ),
                const SizedBox(height: MjGrid.s3),
                if (state.jankPromptMutedForSession) ...[
                  MjPillButton(
                    label: '重新开启本会话掉帧提醒',
                    expand: true,
                    filled: false,
                    onPressed: state.resetJankPromptMute,
                  ),
                  const SizedBox(height: MjGrid.s2),
                ],
                MjPillButton(
                  label: '重新检测机型并恢复自动推荐',
                  expand: true,
                  filled: false,
                  onPressed: state.autoOptimize,
                ),
                const SizedBox(height: MjGrid.s4),
                Theme(
                  data: Theme.of(context).copyWith(
                    dividerColor: Colors.transparent,
                  ),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(top: MjGrid.s2),
                    title: Text(
                      '高级外观微调（一般不用改）',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        color: MjColors.textSecondary,
                      ),
                    ),
                    subtitle: Text(
                      '手动微调毛玻璃透明度、圆角与按压弹性',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: MjColors.textMuted,
                      ),
                    ),
                    children: [
                      _GlassSlider(
                        label: '玻璃不透明度',
                        value: g.opacity,
                        min: 0.5,
                        max: 1,
                        divisions: 50,
                        text: g.opacity.toStringAsFixed(2),
                        onChanged: (v) =>
                            state.setGlass(g.copyWith(opacity: v)),
                      ),
                      _GlassSlider(
                        label: '色散强度',
                        value: g.dispersion,
                        min: 0,
                        max: 1,
                        divisions: 100,
                        text: g.dispersion.toStringAsFixed(2),
                        onChanged: (v) =>
                            state.setGlass(g.copyWith(dispersion: v)),
                      ),
                      _GlassSlider(
                        label: '弹性强度',
                        value: g.elasticity,
                        min: 0,
                        max: 1,
                        divisions: 100,
                        text: g.elasticity.toStringAsFixed(2),
                        onChanged: (v) =>
                            state.setGlass(g.copyWith(elasticity: v)),
                      ),
                      _GlassSlider(
                        label: '统一圆角',
                        value: g.radius,
                        min: 8,
                        max: 36,
                        divisions: 28,
                        text: '${g.radius.round()}px',
                        onChanged: (v) =>
                            state.setGlass(g.copyWith(radius: v)),
                      ),
                      const SizedBox(height: MjGrid.s2),
                      MjPillButton(
                        label: '恢复高级微调默认值',
                        expand: true,
                        filled: false,
                        onPressed: () => state.setGlass(GlassSettings.defaults),
                      ),
                    ],
                  ),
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
            RemoteConfigService.instance.legalText(
              terms ? kTermsOfService : kPrivacyPolicy,
            ),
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

/// 账户折子：头像、昵称、积分余额与签到 / 流水入口。
class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.user,
    required this.name,
    required this.initial,
    required this.points,
    required this.onOpenAccount,
  });

  final MjUser? user;
  final String name;
  final String initial;
  final double points;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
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
                        MaterialPageRoute(builder: (_) => const AuthPage()),
                      )
                    : onOpenAccount,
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
            user == null ? '登录可见' : fmtPoints(points),
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: user == null ? 26 : 38,
              height: 1.05,
              letterSpacing: -0.5,
              color: user == null ? MjColors.textMuted : MjColors.goldBright,
              fontFeatures: MjFont.tabularNums,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '积分余额',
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
                ? () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const AuthPage()))
                : onOpenAccount,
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
    );
  }
}

/// 本地优先说明卡：出生资料不上传，入口直达资料总目。
class _MyChartCard extends StatelessWidget {
  const _MyChartCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final chart = state.myChart;
    final natal = chart == null ? null : buildPersonalNatal(chart);
    return MjPaperCard(
      key: const ValueKey('profile-my-chart-card'),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const MyChartPage()),
      ),
      padding: const EdgeInsets.fromLTRB(
        MjGrid.s4,
        MjGrid.s3,
        MjGrid.s4,
        MjGrid.s3,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              color: MjColors.goldBright.withValues(alpha: 0.12),
              border: Border.all(
                color: MjColors.goldBright.withValues(alpha: 0.4),
              ),
            ),
            child: Icon(
              Icons.person_pin_circle_outlined,
              size: 18,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '我的命盘',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 15,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  natal == null
                      ? '选择或添加命盘，QQ 机器人可查个人黄历与今日运势'
                      : '${natal.displayName} · ${natal.genderLabel} · ${natal.birthLine}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: MjColors.goldBright,
          ),
        ],
      ),
    );
  }
}

class _LocalFirstCard extends StatelessWidget {
  const _LocalFirstCard({required this.onOpenKnowledge});

  final VoidCallback? onOpenKnowledge;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '本地优先 · 数据留在手机',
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
            '出生资料不上传服务器；排盘与人生走势线都在设备内完成。'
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
            onTap: onOpenKnowledge,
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
    );
  }
}

/// 设置与常用工具入口：分组清晰，每项一行大白话说明。
class _QuickEntries extends StatelessWidget {
  const _QuickEntries({
    required this.onOpenUpdate,
    required this.onOpenGlass,
    required this.onOpenKnowledge,
    required this.onOpenTheme,
    required this.onOpenLanguage,
    required this.onOpenReading,
    this.glassFxLevelLabel = '自动：当前 50%',
    this.themeLabel = '墨韵 · 墨金',
    this.languageLabel = '中文',
    this.readingLabel = '字号 1.0× · 护眼未关',
  });

  final VoidCallback onOpenUpdate;
  final VoidCallback onOpenGlass;
  final VoidCallback? onOpenKnowledge;
  final VoidCallback onOpenTheme;
  final VoidCallback onOpenLanguage;
  final VoidCallback onOpenReading;
  final String glassFxLevelLabel;
  final String themeLabel;
  final String languageLabel;
  final String readingLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SettingGroupLabel('偏好设置'),
        const SizedBox(height: MjGrid.s2),
        Row(
          children: [
            Expanded(
              child: _Quick(
                key: const ValueKey('profile-theme-entry'),
                title: L10n.t('界面颜色', 'Appearance'),
                note: L10n.t('$themeLabel · 点击切换整体配色', '$themeLabel · Tap to change theme'),
                onTap: onOpenTheme,
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Expanded(
              child: _Quick(
                key: const ValueKey('profile-language-entry'),
                title: L10n.t('语言设置', 'Language'),
                note: L10n.t('$languageLabel · 点击切换界面语言', '$languageLabel · Tap to change language'),
                onTap: onOpenLanguage,
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s2),
        _Quick(
          key: const ValueKey('profile-reading-entry'),
          title: L10n.t('阅读与交互', 'Reading & Interaction'),
          note: L10n.t('$readingLabel · 字号、护眼暖纸与触感反馈', '$readingLabel · Text size, eye-care paper & haptics'),
          onTap: onOpenReading,
        ),
        const SizedBox(height: MjGrid.s4),
        const _SettingGroupLabel('外观与流畅度'),
        const SizedBox(height: MjGrid.s2),
        _Quick(
          key: const ValueKey('profile-glass-fx-entry'),
          title: '画质与特效',
          note: '$glassFxLevelLabel · 画质、帧率与毛玻璃同步调节',
          onTap: onOpenGlass,
        ),
        const SizedBox(height: MjGrid.s4),
        const _SettingGroupLabel('常用工具'),
        const SizedBox(height: MjGrid.s2),
        Row(
          children: [
            Expanded(
              child: _Quick(
                title: 'AI 解读历史',
                note: '随时回看之前生成过的解读全文，支持单条删除',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AiHistoryPage()),
                ),
              ),
            ),
            const SizedBox(width: MjGrid.s2),
            Expanded(
              child: _Quick(
                title: '软件与更新',
                note: '查看当前版本、更新日志与检查新版本',
                onTap: onOpenUpdate,
              ),
            ),
          ],
        ),
        const SizedBox(height: MjGrid.s2),
        _Quick(
          title: '背景音乐',
          note: '搜歌与在线播放，也可点右下角 ♪ 打开',
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const MusicPage())),
        ),
      ],
    );
  }
}

class _SettingGroupLabel extends StatelessWidget {
  const _SettingGroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: MjColors.textMuted,
      ),
    );
  }
}

class _SyncedParamRow extends StatelessWidget {
  const _SyncedParamRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 界面颜色风格：墨韵 / 宣纸整体切换，仅保存本机。
class _ThemeStyleCard extends StatelessWidget {
  const _ThemeStyleCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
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
                '仅本机生效',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 11,
                  letterSpacing: 0.4,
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
    );
  }
}

/// 阅读与交互偏好：正文字号、护眼暖纸与触感反馈。
class _ReadingPrefsCard extends StatelessWidget {
  const _ReadingPrefsCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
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
                  Icons.menu_book_rounded,
                  size: 15,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(width: 9),
              Text(
                '阅读与交互偏好',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 16,
                  letterSpacing: 0.8,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '阅读偏好 · 仅本机',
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
            '字号、护眼暖纸与触感反馈会同步到解读长文、AI 历史详情与术数阅读页。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              height: 1.65,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Text(
            '正文字号',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final step in const [
                (0.9, '0.9× 紧凑'),
                (1.0, '1.0× 标准'),
                (1.15, '1.15× 舒适'),
                (1.3, '1.3× 大字'),
              ])
                GestureDetector(
                  onTap: () => state.setReadingFontScale(step.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                      color: state.readingFontScale == step.$1
                          ? MjColors.goldBright.withValues(alpha: 0.16)
                          : null,
                      border: Border.all(
                        color: state.readingFontScale == step.$1
                            ? MjColors.goldBright
                            : MjColors.goldLine.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      step.$2,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: state.readingFontScale == step.$1
                            ? MjColors.goldBright
                            : MjColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s3),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: state.eyeCareMode
                  ? MjColors.eyeCarePaper
                  : MjColors.goldBright.withValues(alpha: 0.05),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              '实时预览：命宫主星与四化会按当前字号展开，方便确认阅读舒适度。',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13.5,
                height: 1.7,
                color: state.eyeCareMode
                    ? MjColors.eyeCareInk
                    : MjColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '护眼暖纸阅读',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    Text(
                      '长文阅读改用暖纸底与墨色正文',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: state.eyeCareMode,
                activeTrackColor: MjColors.goldLine,
                activeThumbColor: MjColors.inkDeepest,
                onChanged: (v) => state.setEyeCareMode(v),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '安卓触感反馈',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    Text(
                      '开关切换时可试触一次轻反馈',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: state.hapticEnabled,
                activeTrackColor: MjColors.goldLine,
                activeThumbColor: MjColors.inkDeepest,
                onChanged: (v) async {
                  await state.setHapticEnabled(v);
                  if (v) state.triggerHaptic();
                },
              ),
            ],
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
        ? MjColors.previewLightTop
        : MjColors.previewInkTop;
    final previewBottom = isLight
        ? MjColors.previewLightBottom
        : MjColors.previewInkBottom;
    final previewLine = isLight
        ? MjColors.previewLightLine
        : MjColors.previewInkLine;
    final previewSoft = isLight
        ? MjColors.previewLightSoft
        : MjColors.previewInkSoft;
    final previewCard = isLight
        ? MjColors.previewLightCard
        : MjColors.previewInkCard;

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
                        ? MjColors.previewLightLine.withValues(alpha: 0.20)
                        : MjColors.previewInkSoft.withValues(alpha: 0.20),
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
                                ? MjColors.previewLightLine.withValues(
                                    alpha: 0.16,
                                  )
                                : MjColors.previewInkSoft.withValues(
                                    alpha: 0.16,
                                  ),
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
                                ? MjColors.paperWhite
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
  const _Quick({super.key, required this.title, required this.note, required this.onTap});

  final String title;
  final String note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.inner,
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
        await copyToClipboard(copyValue ?? value);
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
        _notice = '签到成功，+${fmtPoints(res.amount)} 积分，当前 ${fmtPoints(res.balance)} 分。';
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
                                  color: MjColors.goldLine.withValues(
                                    alpha: 0.18,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: MjColors.goldBright,
                                    width: 0.8,
                                  ),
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
                          fmtPoints(widget.state.points),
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
                                            '余额 ${fmtPoints(tx.balance)}',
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
                                '${tx.amount > 0 ? '+' : ''}${fmtPoints(tx.amount)}',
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

  static String _n(double v) {
    if (v == v.roundToDouble()) return v.round().toString();
    final one = (v * 10).round() / 10.0;
    if (one == one.roundToDouble()) return one.round().toString();
    return one.toStringAsFixed(1);
  }

  static String _surchargeLine({
    required double surcharge,
    required double chart,
    required double quick,
    required double full,
  }) {
    final detail =
        '排盘 ${_n(chart)} 积分 · 快速 ${_n(quick)} 积分 · 完整 ${_n(full)} 积分';
    if ((surcharge - 1).abs() < 0.001) return detail;
    return '×${_n(surcharge)} ｜ $detail';
  }

  @override
  Widget build(BuildContext context) {
    final r = rewards;
    final discountLabel = _n(r.discountRate * 10);
    final rows = <(String, String)>[
      ('排盘 · 盘面', '${_n(r.chart)} 积分'),
      (
        '快速解读',
        '${_n(r.quick)} 积分（验证邮箱 ${_n(r.quick * r.discountRate)}）',
      ),
      (
        '完整解读',
        '${_n(r.full)} 积分（验证邮箱 ${_n(r.full * r.discountRate)}）',
      ),
      (
        '紫微斗数',
        _surchargeLine(
          surcharge: r.ziweiSurcharge,
          chart: r.ziweiChart,
          quick: r.ziweiQuick,
          full: r.ziweiFull,
        ),
      ),
      (
        '墨荆专属解读',
        '仅紫微斗数 · ${_n(r.ziweiExclusive)} 积分（完整解读 2 倍）',
      ),
      (
        '双人合盘',
        _surchargeLine(
          surcharge: r.hemingSurcharge,
          chart: r.hemingChart,
          quick: r.hemingQuick,
          full: r.hemingFull,
        ),
      ),
      ('邮箱已验证', '$discountLabel 折'),
      ('每日签到', '+${_n(r.checkinPoints)} 积分'),
      ('邀请好友', '+${_n(r.referralBonus)} 积分'),
      (
        '音乐搜索',
        '${RemoteConfigService.instance.config.musicSearchPoints} 积分/次 ｜ 仅支持在线试听',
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
          Text(
            '换算标准：1 元 = 100 积分（验证邮箱后 AI 解读享 $discountLabel 折）',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              height: 1.5,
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


/// 「我的」页会员入口（v2.7.4）：展示当前会员等级与到期时间。
class _RedeemCodeCard extends StatelessWidget {
  const _RedeemCodeCard();

  Future<void> _openSheet(BuildContext context) async {
    final state = AppScope.read(context);
    if (state.token == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先登录后再兑换兑换码')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _RedeemCodeSheet(state: state),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: InkWell(
        key: const ValueKey('profile-redeem-code-card'),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        onTap: () => _openSheet(context),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: MjColors.goldLine.withValues(alpha: 0.12),
              ),
              child: Icon(
                Icons.confirmation_number_outlined,
                size: 18,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L10n.t('兑换码兑换', 'Redeem Code'),
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    L10n.t('输入兑换码，领取积分或会员权益', 'Enter a code for points or membership'),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              L10n.t('去兑换', 'Redeem'),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.goldBright,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: MjColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _RedeemCodeSheet extends StatefulWidget {
  const _RedeemCodeSheet({required this.state});
  final AppState state;

  @override
  State<_RedeemCodeSheet> createState() => _RedeemCodeSheetState();
}

class _RedeemCodeSheetState extends State<_RedeemCodeSheet> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _success;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _humanize(Object e) {
    if (e is MjApiException) {
      try {
        final m = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(e.body);
        if (m != null) return m.group(1)!;
      } catch (_) {}
      if (e.statusCode == 422) return '兑换码无效、已过期或已被用完';
      if (e.statusCode == 409) return '该兑换码已被使用过';
      if (e.needsAuth) return '登录已过期，请重新登录';
    }
    return '兑换失败，请检查兑换码后重试';
  }

  Future<void> _submit() async {
    final code = _ctrl.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入兑换码');
      return;
    }
    final token = widget.state.token;
    if (token == null) {
      setState(() => _error = '请先登录后再兑换');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _success = null;
    });
    try {
      final res = await MjHttp.instance.postJson(
        '/api/auth/v1/rewards/redeem',
        token: token,
        body: {'code': code},
      );
      final map = res is Map ? res.cast<String, dynamic>() : <String, dynamic>{};
      final points = map['amount'] ?? map['points'] ?? 0;
      final vipDays = map['vipDays'] ?? 0;
      final vipLevel = map['vipLevel'] ?? 0;
      final parts = <String>[];
      if (points is num && points > 0) parts.add('+${points.toInt()} 积分');
      if (vipDays is num && vipDays > 0) {
        parts.add(vipLevel is num && vipLevel > 0 ? '${vipLevel.toInt()} 级会员 +${vipDays.toInt()} 天' : '会员 +${vipDays.toInt()} 天');
      }
      final msg = parts.isEmpty ? '兑换成功，权益已到账' : '兑换成功：${parts.join('，')}';
      try {
        await widget.state.refreshUser();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _busy = false;
        _success = msg;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _humanize(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: MjColors.dialogFace,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border.all(color: MjColors.hairline),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: MjColors.goldLine.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                L10n.t('兑换码兑换', 'Redeem Code'),
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                L10n.t('兑换成功后积分与会员权益立即到账；会员到期自动收回。',
                    'Points and membership activate immediately; membership expires automatically.'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('redeem-code-input'),
                controller: _ctrl,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(color: MjColors.textPrimary),
                decoration: InputDecoration(
                  hintText: L10n.t('请输入兑换码', 'Enter your code'),
                  hintStyle: TextStyle(color: MjColors.textMuted),
                  filled: true,
                  fillColor: MjColors.surfaceSubtle,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: MjColors.hairline),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: MjColors.error, fontSize: 12)),
              ],
              if (_success != null) ...[
                const SizedBox(height: 8),
                Text(_success!,
                    style: TextStyle(color: MjColors.goldBright, fontSize: 12)),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('redeem-code-submit'),
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: MjColors.goldBright,
                    foregroundColor: MjColors.textOnGold,
                  ),
                  child: Text(_busy ? '兑换中…' : '立即兑换'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 解读等级卡（v2.8.1）：面向所有用户，不是会员专属。
/// 展示当前等级、累计解读次数、升级进度与等级每日免费解读额度（Lv.1 快速×1 /
/// Lv.2 快速×2 / Lv.3 快速×2 + 完整×1；更高等级已由服务端预留）。
class _InterpretLevelCard extends StatelessWidget {
  const _InterpretLevelCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final r = state.rewards;
    final lv = (r?.interpretLevel ?? 1).clamp(1, 10);
    final lvName = r?.interpretLevelName ?? '初识';
    final lvCount = r?.interpretCount ?? 0;
    const thresholds = <int, int>{
      1: 0, 2: 3, 3: 10, 4: 25, 5: 50,
      6: 100, 7: 200, 8: 400, 9: 800, 10: 1500,
    };
    final nextAt = r?.interpretNextThreshold ?? thresholds[lv + 1];
    final nextLv = r?.interpretNextLevel ?? (lv < 10 ? lv + 1 : null);
    final nextName = r?.interpretNextName ?? _levelName(lv < 10 ? lv + 1 : 10);
    final remaining = r?.interpretRemaining ?? (nextAt == null ? 0 : (nextAt - lvCount).clamp(0, 99999));
    final curMin = thresholds[lv] ?? 0;
    final progress = r == null
        ? 0.0
        : (nextAt == null || nextAt <= curMin
            ? 1.0
            : ((lvCount - curMin) / (nextAt - curMin)).clamp(0.0, 1.0));
    final nextLine = r == null
        ? L10n.t('登录后自动同步解读等级进度', 'Sign in to sync reading progress')
        : nextAt == null
            ? L10n.t('已达到最高等级 · 墨荆宗师', 'Maximum level reached · Mojing Master')
            : L10n.t('距离 Lv.$nextLv ${L10n.auto(nextName)} 还差 ${remaining < 0 ? 0 : remaining} 次解读',
                '${remaining < 0 ? 0 : remaining} more readings to Lv.$nextLv ${L10n.auto(nextName)}');
    final qLimit = r?.levelQuickLimit ?? 0;
    final qRem = r?.levelQuickRemaining ?? 0;
    final fLimit = r?.levelFullLimit ?? 0;
    final fRem = r?.levelFullRemaining ?? 0;
    final eLimit = r?.levelExclusiveLimit ?? 0;
    final eRem = r?.levelExclusiveRemaining ?? 0;
    final perkParts = <String>[
      if (qLimit > 0)
        L10n.t('快速解读 $qRem/$qLimit 次', 'Quick $qRem/$qLimit'),
      if (fLimit > 0)
        L10n.t('完整解读 $fRem/$fLimit 次', 'Full $fRem/$fLimit'),
      if (eLimit > 0)
        L10n.t('深度解读 $eRem/$eLimit 次', 'Deep $eRem/$eLimit'),
    ];
    final perkLine = r == null
        ? L10n.t('登录后查看今日免费解读额度', 'Sign in to view today\'s free quota')
        : (perkParts.isEmpty
            ? L10n.t('今日等级免费额度已用完或当前等级暂无额度', 'No level free quota left today')
            : L10n.t('今日等级免费额度：${perkParts.join(' · ')}', 'Today free: ${perkParts.join(' · ')}'));
    final overrideOn = r?.interpretLevelOverride != null;
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: Container(
        key: const ValueKey('profile-interpret-level-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: MjColors.goldLine.withValues(alpha: 0.12),
                  ),
                  child: Icon(Icons.auto_awesome_rounded, size: 18, color: MjColors.goldBright),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        L10n.t('解读等级 · Lv.$lv $lvName', 'Reading Level · Lv.$lv ${L10n.auto(lvName)}'),
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 16,
                          color: MjColors.goldBright,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        overrideOn
                            ? L10n.t('已解读 $lvCount 次 · 等级由管理员调整', '$lvCount reads · Level set by admin')
                            : L10n.t('已解读 $lvCount 次 · 所有用户都可成长升级', '$lvCount reads · Every user can level up'),
                        style: TextStyle(fontFamily: MjFont.sans, fontSize: 11, color: MjColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: MjColors.goldBright.withValues(alpha: 0.14),
                    border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'Lv.$lv',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: MjColors.goldBright,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: MjColors.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(MjColors.goldBright),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              nextLine,
              style: TextStyle(fontFamily: MjFont.sans, fontSize: 11, color: MjColors.textMuted),
            ),
            const SizedBox(height: 6),
            Text(
              perkLine,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11.5,
                color: MjColors.goldLine,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              L10n.t('每日免费额度按自然日刷新，与会员每日免费解读叠加；更高等级额度已预留。',
                  'Daily quota resets each day and stacks with member free reads; higher levels are reserved.'),
              style: TextStyle(fontFamily: MjFont.sans, fontSize: 10, color: MjColors.textMuted, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }

  static String _levelName(int lv) {
    const names = <int, String>{
      1: '初识', 2: '启明', 3: '探微', 4: '通幽', 5: '洞玄',
      6: '知微', 7: '观澜', 8: '执象', 9: '合道', 10: '墨荆宗师',
    };
    return names[lv] ?? '初识';
  }
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final r = state.rewards;
    final active = r?.membershipActive ?? false;
    final level = r?.membershipLevel ?? 0;
    final name = active
        ? (level == 2 ? L10n.t('SVIP', 'SVIP') : L10n.t('VIP', 'VIP'))
        : L10n.t('免费用户', 'Free Plan');
    final sub = active
        ? L10n.t('会员每日免费解读剩余 ${r?.dailyFreeRemaining ?? 0}/${r?.dailyFreeLimit ?? 0} 次',
            'Member daily free reads ${r?.dailyFreeRemaining ?? 0}/${r?.dailyFreeLimit ?? 0}')
        : L10n.t('开通 VIP / SVIP · 解锁更多模型群组与会员每日免费解读',
            'Upgrade to VIP / SVIP · More model groups and daily member free reads');
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: InkWell(
        key: const ValueKey('profile-membership-card'),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MembershipPage()),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: MjColors.goldLine.withValues(alpha: 0.12),
              ),
              child: Icon(
                Icons.diamond_outlined,
                size: 18,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active
                        ? name
                        : '${L10n.t('墨荆会员', 'Mojing Membership')} · $name',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: active ? MjColors.goldBright : MjColors.textPrimary,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              active
                  ? L10n.t('查看权益', 'View')
                  : L10n.t('去开通', 'Upgrade'),
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.goldBright,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: MjColors.goldBright,
            ),
          ],
        ),
      ),
    );
  }
}

/// 「我的」页语言设置卡（v2.7.4）：中文 / English，仅本机保存。
class _LanguageCard extends StatelessWidget {
  const _LanguageCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    Widget option(AppLang lang, String label, String hint) {
      final active = state.appLang == lang;
      return Expanded(
        child: GestureDetector(
          key: ValueKey('lang-option-${lang.name}'),
          onTap: () => state.setAppLanguage(lang),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              color: active
                  ? MjColors.goldBright.withValues(alpha: 0.16)
                  : null,
              border: Border.all(
                color: active
                    ? MjColors.goldBright
                    : MjColors.goldLine.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 13,
                    color: active
                        ? MjColors.goldBright
                        : MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 10.5,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return MjPaperCard(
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
                  Icons.translate_rounded,
                  size: 15,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(width: 9),
              Text(
                L10n.t('语言设置', 'Language'),
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 16,
                  letterSpacing: 0.8,
                  color: MjColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                L10n.t('仅本机生效', 'Local only'),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            L10n.t(
              '界面与复制内容默认全中文；切换 English 后主界面、综合、我的与会员页即时切换。',
              'Interface and copied text default to Chinese. English switches the shell, Overview, Me and Membership instantly.',
            ),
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
              option(AppLang.zh, '中文', '默认 · 全中文文案'),
              const SizedBox(width: MjGrid.s2),
              option(AppLang.en, 'English', 'Interface language'),
            ],
          ),
        ],
      ),
    );
  }
}

/// 「我的」页独立积分充值卡片入口（不再藏在账户面板里）。
class _RechargeCard extends StatelessWidget {
  const _RechargeCard();

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: InkWell(
        key: const ValueKey('profile-recharge-card'),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PurchasePage()),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: MjColors.goldLine.withValues(alpha: 0.12),
              ),
              child: Icon(
                Icons.add_card_rounded,
                size: 18,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '积分充值',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '官方直充 · 支付宝 / 微信支付 · 到账自动入账',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '去充值',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.goldBright,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: MjColors.goldBright,
            ),
          ],
        ),
      ),
    );
  }
}

/// 「我的」页模型身份群组内购入口（v2.6.2）。
class _ModelGroupCard extends StatelessWidget {
  const _ModelGroupCard();

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      radius: MjRadius.outer,
      padding: const EdgeInsets.all(MjGrid.s4),
      child: InkWell(
        key: const ValueKey('profile-model-group-card'),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ModelGroupPurchasePage()),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: MjColors.goldLine.withValues(alpha: 0.12),
              ),
              child: Icon(
                Icons.workspace_premium_rounded,
                size: 18,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '模型身份群组',
                    style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '按需解锁 · 默认免费 DeepSeek · 支付成功自动开通',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '去解锁',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.goldBright,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: MjColors.goldBright,
            ),
          ],
        ),
      ),
    );
  }
}
