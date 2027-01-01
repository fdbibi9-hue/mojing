/// 墨荆 · 应用入口。
///
/// 启动链（对标"王者荣耀"式启动）：
/// ```
/// 开屏动画（约 3 秒）→ 动画结束后检查资源热更新 → 结果就绪 → 淡入主界面
/// ```
/// 开屏由 `OpeningPage` 承担；本文件只负责把状态挂上树、决定进入时机。
///
/// 主界面结构：五栏懒加载 IndexedStack + 底部固定导航。
/// 关键约束（UI 文档 1.3）：
/// - 导航只在主界面出现；排盘/解读等全屏页走独立 Navigator，不复用这层
/// - 首次访问某栏才实例化，已访问页面常驻；点击即时切换，不销毁重建、不滚过中间页
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import './ui_kit.dart';
import 'package:flutter/services.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart'
    show MojingHotUpdate, SoftRestartScope;

import 'app_flavor.dart';
import 'app_version.dart';
import 'data/catalog.dart';
import 'remote/api_client.dart' show isMjApiConfigured, mjApiBase;
import 'design/tokens.dart';
import 'music/player_controller.dart';
import 'state/remote_config.dart';
import 'state/ux_copy.dart';
import 'widgets/music_mini.dart';
import 'widgets/liquid_glass.dart';
import 'pages/music_page.dart';
import 'pages/bazi_page.dart';
import 'pages/catalog_page.dart';
import 'pages/chart_page.dart';
import 'pages/heming_page.dart';
import 'pages/buqua_page.dart';
import 'pages/comprehensive_page.dart';
import 'pages/home_page.dart';
import 'pages/knowledge_page.dart';
import 'pages/profile_page.dart';
import 'pages/vedic_page.dart';
import 'startup/opening_page.dart';
import 'update/app_updater.dart';
import 'update/code_update_dialog.dart';
import 'state/app_state.dart';
import 'state/perf.dart';
import 'widgets/bottom_nav.dart';
import 'pages/methods/method_pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 手机端全局强制竖屏并贴边铺满；Windows / macOS 桌面端没有系统栏与方向锁，
  // 保留默认窗口行为，由下方根布局负责按竖屏版心居中展示。
  final mobile = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (mobile) {
    // 全局强制竖屏（UI 文档：人生走势线取消强制横屏，全局强制竖屏）
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    // 贴边铺满：系统栏透明，App 画到刘海与手势条后面。
    // 之前没开这个，Flutter 视图与窗口之间会留边，露出窗口背景（白色）。
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
    );
  }

  // 资源热更 v2：必须在读取任何热更资源前初始化（恢复中断切换、崩溃保护、
  // 指向生效目录）。内部不抛异常；Rust 库加载失败时自动退回内置/legacy 资源。
  // 未配置后端地址（MJ_API）时跳过联网热更，直接使用内置资源。
  if (isMjApiConfigured) {
    try {
      await MojingHotUpdate.init(
        manifestUrl: Uri.parse('$mjApiBase/res/v2/manifest.json'),
        appVersion: kAppVersion,
        builtInResourceVersion: '0',
        reportUrl: Uri.parse('$mjApiBase/api/app/res-update-report'),
      ).timeout(const Duration(seconds: 6));
    } catch (_) {
      // 超时：本次启动不启用 v2，下次再试
    }
  }

  // 本地缓存先读出来：开屏期间就读完，进入时界面直接有数据，不再闪一次加载
  final state = AppState();
  await state.bootstrap();

  runApp(SoftRestartScope(child: MojingApp(state: state)));
}

class MojingApp extends StatefulWidget {
  const MojingApp({super.key, required this.state});

  final AppState state;

  @override
  State<MojingApp> createState() => _MojingAppState();
}

class _MojingAppState extends State<MojingApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.attachGlassFxJankMonitor();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 测试环境不拉默认曲，避免启动链用例被网络与音频插件拖住。
      if (const bool.fromEnvironment('FLUTTER_TEST')) return;
      unawaited(MusicPlayerController.instance.ensureDefaultTrackAutoPlay());
      // 远程动态配置：先恢复本地缓存，再后台静默刷新，不阻塞首帧。
      unawaited(RemoteConfigService.instance.start());
    });
  }

  @override
  void dispose() {
    widget.state.detachGlassFxJankMonitor();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.state.setGlassFxMonitorPaused(state != AppLifecycleState.resumed);
    MusicPlayerController.instance.handleAppLifecycleState(state);
    if (state == AppLifecycleState.resumed &&
        !const bool.fromEnvironment('FLUTTER_TEST')) {
      unawaited(RemoteConfigService.instance.refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      // 画质 / 玻璃参数随 AppState 变化下发到整棵树
      child: ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final eyeCare = widget.state.eyeCareMode;
          final theme = MjTheme.build(widget.state.themeStyle, eyeCare);
          final isInk = widget.state.themeStyle != MjThemeStyle.light && !eyeCare;
          return MjPerfScope(
            flags: widget.state.perfFlags,
            child: MaterialApp(
              title: '墨荆',
              debugShowCheckedModeBanner: false,
              // 两套整体风格均由令牌动态生成：墨金深色 / 水墨淡灰
              theme: theme,
              darkTheme: theme,
              themeMode: widget.state.themeStyle == MjThemeStyle.light
                  ? ThemeMode.light
                  : ThemeMode.dark,
              builder: (context, child) {
                // 部分机型（如 OnePlus Ace 3 Pro）系统字体放大到 1.8–2.0 倍时，
                // 表单、页头和底部导航会被撑破或遮挡。全应用统一把字号倍率
                // 限制在 1.3 以内（仍保留无障碍放大），再由各页做窄屏自适应。
                final mq = MediaQuery.of(context);
                final rawScale = mq.textScaler.scale(14) / 14;
                final safeScale = rawScale.isFinite
                    ? rawScale.clamp(0.85, 1.3).toDouble()
                    : 1.0;
                // 阅读与交互偏好：正文字号倍率在全局根节点统一生效，所有页面一致缩放。
                final readingScale = widget.state.readingFontScale;
                final clamped = mq.copyWith(
                  textScaler: TextScaler.linear(safeScale * readingScale),
                );
                return MediaQuery(
                  data: clamped,
                  child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle(
                      statusBarColor: Colors.transparent,
                      statusBarIconBrightness: isInk
                          ? Brightness.light
                          : Brightness.dark,
                      statusBarBrightness: isInk
                          ? Brightness.dark
                          : Brightness.light,
                      systemNavigationBarColor: Colors.transparent,
                      systemNavigationBarIconBrightness: isInk
                          ? Brightness.light
                          : Brightness.dark,
                      systemNavigationBarDividerColor: Colors.transparent,
                    ),
                    child: MjLiquidRuntime(
                      animationsEnabled: widget.state.perfFlags.animationsEnabled,
                      glowEnabled: widget.state.perfFlags.glowEnabled,
                      tickMs: widget.state.perfFlags.tier == PerfTier.extreme
                          ? 33
                          : 40,
                      child: _constrainDesktopWidth(
                        child ?? const SizedBox.shrink(),
                        clamped,
                      ),
                    ),
                  ),
                );
              },
              home: const _Bootstrap(),
            ),
          );
        },
      ),
    );
  }
}

/// 桌面端版心：手机 UI 按 390–430 逻辑像素设计，Windows / macOS 窗口放宽时
/// 仍以 540 逻辑像素竖屏版心居中呈现，避免 Row / 固定宽度卡片被强行拉散。
/// 手机与平板保持原样。
Widget _constrainDesktopWidth(Widget child, MediaQueryData mq) {
  if (defaultTargetPlatform != TargetPlatform.windows &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    return child;
  }
  const maxWidth = 540.0;
  if (mq.size.width <= maxWidth) return child;
  final framed = mq.copyWith(size: Size(maxWidth, mq.size.height));
  return ColoredBox(
    color: MjColors.inkDeepest,
    child: Center(
      child: SizedBox(
        width: maxWidth,
        height: mq.size.height,
        child: MediaQuery(data: framed, child: child),
      ),
    ),
  );
}

/// 启动层：先开屏，再进主界面。
class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  bool _entered = false;

  void _handleOpeningFinished() {
    setState(() => _entered = true);
    _promptPendingCodeUpdate();
  }

  /// 开屏检查发现新版本后，进入主界面再弹窗，避免开屏动画截断提示。
  Future<void> _promptPendingCodeUpdate() async {
    await Future<void>.delayed(const Duration(milliseconds: 420));
    if (!mounted) return;
    final manifest = AppUpdater.instance.takePendingCodeUpdate();
    if (manifest == null) return;
    await showCodeUpdateDialog(context, manifest);
  }

  @override
  Widget build(BuildContext context) {
    // 订阅 AppState：切换整体颜色风格时让主界面整棵树按新色板重建，
    // 同时保留当前栏位（例如停留在「我的」），不重播开屏。
    final state = AppScope.of(context);
    return AnimatedSwitcher(
      duration: kNoEffectsBuild ? Duration.zero : MjMotion.page,
      switchInCurve: MjMotion.softOut,
      switchOutCurve: MjMotion.softInOut,
      child: _entered
          ? RootShell(
              key: ValueKey('shell-${state.themeStyle.id}'),
              initialIndex: state.rootTab,
            )
          : OpeningPage(
              key: const ValueKey('opening'),
              onFinished: _handleOpeningFinished,
            ),
    );
  }
}

/// 主界面外壳：五栏 + 底部导航。
class RootShell extends StatefulWidget {
  const RootShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  late int _index = widget.initialIndex.clamp(0, 4);
  late final List<bool> _loaded = List<bool>.generate(
    5,
    (i) => i == _index,
  );
  late final List<Widget?> _pages = List<Widget?>.filled(5, null);
  bool _tabSynced = false;
  DateTime? _exitArmedAt;

  @override
  void initState() {
    super.initState();
    // 进入主界面 10 秒后标记本次启动健康（热更崩溃保护）；
    // 资源检查已在开屏完成，这里不再重复静默检查。
    MojingHotUpdate.instance?.onAppStarted(silentCheck: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_tabSynced) {
      _tabSynced = true;
      AppScope.read(context).setRootTab(_index);
    }
  }

  void _goTo(int i) {
    final next = i.clamp(0, 4);
    AppScope.read(context).setRootTab(next);
    if (next == _index && _loaded[next] && _pages[next] != null) return;
    setState(() {
      _loaded[next] = true;
      _index = next;
    });
  }

  /// 全屏页：独立 Navigator，压掉底部导航
  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  /// 任意命类入口：专属页走页面，其余按路由映射进术数工作台
  void _openRoute(String route) {
    switch (route) {
      case '/chart':
        _push(const ChartPage());
      case '/bazi':
        _push(const BaziPage());
      case '/vedic':
        _push(const VedicPage());
      case '/heming':
        _push(const HemingPage());
      case '/buqua':
        _push(const BuquaPage());
      default:
        final id = kRouteToWorkbenchId[route];
        if (id != null) _push(buildMethodPage(id));
    }
  }

  void _openMainChart(String kind) {
    switch (kind) {
      case 'bazi':
        _push(const BaziPage());
      case 'vedic':
        _push(const VedicPage());
      case 'ziwei':
      default:
        _push(const ChartPage());
    }
  }

  /// 顶层主界面拦截系统返回：非首页先回首页；首页 2 秒内连按两次才退出。
  void _onRootPop(bool didPop, Object? result) {
    if (didPop) return;
    if (_index != 0) {
      _goTo(0);
      return;
    }
    final now = DateTime.now();
    final armed = _exitArmedAt;
    if (armed != null && now.difference(armed) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _exitArmedAt = now;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '再按一次退出墨荆',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              color: MjColors.textPrimary,
            ),
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: MjColors.inkRaised,
        ),
      );
  }

  Widget _buildTab(int i) {
    switch (i) {
      case 1:
        return CatalogPage(
          onOpenShushu: (id) => _push(buildMethodPage(id)),
          onOpenMainChart: _openMainChart,
        );
      case 2:
        return KnowledgePage(onOpenShushu: (id) => _push(buildMethodPage(id)));
      case 3:
        return ComprehensivePage(
          onOpenShushu: (id) => _push(buildMethodPage(id)),
        );
      case 4:
        return ProfilePage(
          onOpenChart: (birth) => _push(ChartPage(initial: birth)),
          onOpenCatalog: () => _goTo(1),
          onOpenKnowledge: () => _goTo(2),
        );
      case 0:
      default:
        return HomePage(
          onStartChart: () => _openMainChart('ziwei'),
          onOpenCatalog: () => _goTo(1),
          onOpenMainChart: _openMainChart,
          onOpenRoute: _openRoute,
          onOpenLastChart: (birth) => _push(ChartPage(initial: birth)),
        );
    }
  }

  Widget _tabChild(int i) {
    if (!_loaded[i]) return const SizedBox.shrink();
    return _pages[i] ??= RepaintBoundary(child: _buildTab(i));
  }

  @override
  Widget build(BuildContext context) {
    // 不在此处订阅 AppScope：切栏、积分与偏好变化由各子页自行局部监听，
    // 避免整壳与五个根页面一起全树重建。
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onRootPop,
      child: Scaffold(
        backgroundColor: MjColors.inkDeepest,
        extendBody: true,
        // 内容全屏铺开，轻量纸面底栏悬浮在内容与光场之上；
        // 各主页面底部已预留导航安全区，不会被底栏挡住。
        body: Stack(
          children: [
            IndexedStack(
              index: _index,
              sizing: StackFit.expand,
              children: [
                for (var i = 0; i < 5; i++) _tabChild(i),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: MjBottomNav(
                current: _index,
                onSelected: _goTo,
              ),
            ),
            // 掉帧温和提示：平时不渲染，仅连续掉帧触发时浮现
            const _JankPromptOverlay(),
            // 音乐悬浮徽标：全局常驻，位于导航之上
            MusicBadge(onOpenMusicPage: () => _push(const MusicPage())),
          ],
        ),
      ),
    );
  }
}


/// 全局持续掉帧温和提示小卡片（平时零开销，不占玻璃预算）。
class _JankPromptOverlay extends StatelessWidget {
  const _JankPromptOverlay();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final prompt = state.pendingJankPrompt;
        if (prompt == null) return const SizedBox.shrink();
        final bottomPad = MediaQuery.of(context).viewPadding.bottom + 88;
        final text = prompt.isAutoDowngraded
            ? '${MjUxCopy.jankAutoDowngraded}（当前 ${prompt.toLevel}%）'
            : MjUxCopy.jankSuggestTitle;
        return Positioned(
          left: MjGrid.s4,
          right: MjGrid.s4,
          bottom: bottomPad,
          child: Material(
            key: const ValueKey('mj-jank-prompt-card'),
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                MjGrid.s4,
                MjGrid.s3,
                MjGrid.s4,
                MjGrid.s3,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                color: MjColors.inkRaised,
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.55),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.speed_outlined,
                          size: 16,
                          color: MjColors.goldBright,
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      Expanded(
                        child: Text(
                          text,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12.5,
                            height: 1.5,
                            color: MjColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: MjGrid.s2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        key: const ValueKey('mj-jank-mute-btn'),
                        onPressed: () =>
                            state.dismissJankPrompt(muteSession: true),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: MjGrid.s3,
                            vertical: 4,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          '不再提示',
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12,
                            color: MjColors.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: MjGrid.s2),
                      if (prompt.isAutoDowngraded)
                        FilledButton(
                          key: const ValueKey('mj-jank-ack-btn'),
                          onPressed: () => state.dismissJankPrompt(),
                          style: FilledButton.styleFrom(
                            backgroundColor: MjColors.goldLine,
                            foregroundColor: MjColors.inkDeepest,
                            padding: const EdgeInsets.symmetric(
                              horizontal: MjGrid.s4,
                              vertical: 6,
                            ),
                            shape: const StadiumBorder(),
                            minimumSize: const Size(0, 32),
                          ),
                          child: const Text(
                            '知道了',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      else
                        FilledButton(
                          key: const ValueKey('mj-jank-lower-btn'),
                          onPressed: () {
                            state.acceptJankDowngrade();
                            ScaffoldMessenger.maybeOf(context)
                              ?..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    MjUxCopy.jankLoweredDone,
                                    style: TextStyle(
                                      fontFamily: MjFont.sans,
                                      fontSize: 12.5,
                                      color: MjColors.textPrimary,
                                    ),
                                  ),
                                  duration: const Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: MjColors.inkRaised,
                                ),
                              );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: MjColors.goldLine,
                            foregroundColor: MjColors.inkDeepest,
                            padding: const EdgeInsets.symmetric(
                              horizontal: MjGrid.s4,
                              vertical: 6,
                            ),
                            shape: const StadiumBorder(),
                            minimumSize: const Size(0, 32),
                          ),
                          child: const Text(
                            '降低一档',
                            style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 12,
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
      },
    );
  }
}
