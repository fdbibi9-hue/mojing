// Example: wiring Mojing resource hot update into app-src/lib/main.dart.
// Shows (1) app start + silent update check, (2) manual check entry,
// (3) verifying that resources are loaded from the hot directory after an update.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart';

const appVersion = '1.7.10'; // or PackageInfo.fromPlatform().version

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Must run before any resource is read: recovers interrupted switches,
  // applies crash guard and points ResLoader at the active hot directory.
  final hot = await MojingHotUpdate.init(
    manifestUrl: Uri.parse('https://your-server.example/res/v2/manifest.json'),
    appVersion: appVersion,
    reportUrl: Uri.parse('https://your-server.example/api/app/res-update-report'),
  );

  runApp(SoftRestartScope(child: MojingApp(hot: hot)));
}

class MojingApp extends StatefulWidget {
  final MojingHotUpdate hot;
  const MojingApp({super.key, required this.hot});

  @override
  State<MojingApp> createState() => _MojingAppState();
}

class _MojingAppState extends State<MojingApp> {
  final _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // (2) App start: mark healthy after 10 s, silent check after 3 s.
      widget.hot.onAppStarted();
      // When silent mode is off (or on cellular), prompt the user instead.
      final c = widget.hot.controller;
      c?.addListener(() => _maybePrompt(c));
    });
  }

  bool _prompted = false;

  void _maybePrompt(UpdateController c) {
    final ctx = _navKey.currentContext;
    if (_prompted || ctx == null) return;
    if (c.snapshot.phase == UpdatePhase.available && c.pendingPlan != null) {
      _prompted = true;
      unawaited(showUpdateDialog(ctx, c));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navKey,
      title: '墨荆',
      theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: InkGold.ink),
      home: HomePage(hot: widget.hot),
    );
  }
}

class HomePage extends StatelessWidget {
  final MojingHotUpdate hot;
  const HomePage({super.key, required this.hot});

  @override
  Widget build(BuildContext context) {
    final c = hot.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('墨荆')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // (3) Resources always go through ResLoader / ResImage.
          const ResImage('img/logo.png', height: 96),
          FutureBuilder<dynamic>(
            future: ResLoader.instance.loadJson('cfg/terms.json'),
            builder: (context, snap) => Text('词条数：${(snap.data as Map?)?.length ?? '-'}', style: InkGold.body),
          ),
          const SizedBox(height: 24),
          // (1) Manual check entry.
          if (c != null) CheckUpdateButton(controller: c),
          if (c != null)
            ListTile(
              title: const Text('资源版本', style: InkGold.body),
              subtitle: Text(c.effectiveVersion, style: InkGold.caption),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ResourceVersionPage(controller: c),
              )),
            ),
        ],
      ),
    );
  }
}

/// (3) Programmatic verification after an update, e.g. from a debug menu.
Future<String> verifyActiveResources(MojingHotUpdate hot) async {
  final c = hot.controller;
  if (c == null) return '热更不可用：使用内置资源';
  final info = await c.info();
  final dir = ResLoader.instance.activeDir;
  final source = ResLoader.instance.sourceOf('cfg/terms.json');
  final terms = await ResLoader.instance.loadBytesWithSource('cfg/terms.json');
  return [
    '生效版本: ${info?.version ?? '内置 ${hot.builtInVersion}'}',
    '文件数: ${info?.fileCount ?? 0}',
    'active 目录: ${dir ?? '-'}',
    'cfg/terms.json 来源: ${source.name} (${terms.value.length} bytes, 实际读取 ${terms.source.name})',
    '状态: ${UpdateTexts.phase(c.snapshot.phase)}',
  ].join('\n');
}
