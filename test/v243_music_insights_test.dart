/// v2.4.3：默认背景曲、切后台停播、综合页三盘雷达 / 决策罗盘 / 十年节点。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/comprehensive_insights.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/music/player_controller.dart';
import 'package:mojing_app/pages/chart_page.dart';
import 'package:mojing_app/pages/comprehensive_page.dart';
import 'package:mojing_app/pages/music_page.dart';
import 'package:mojing_app/remote/music_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/widgets/comprehensive_insight_cards.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jia = BirthInfo(
  year: 1990,
  month: 5,
  day: 17,
  hour: 5,
  gender: 'male',
  name: '青木',
);

class FakeMusicAudioBackend implements MusicAudioBackend {
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration?>.broadcast();
  final _playing = StreamController<bool>.broadcast();

  String? url;
  bool looping = false;
  int playCount = 0;
  int pauseCount = 0;
  Duration _position = Duration.zero;
  final Duration _duration = const Duration(minutes: 3);
  bool _isPlaying = false;

  @override
  Future<void> setUrl(String url) async {
    this.url = url;
    _position = Duration.zero;
    _dur.add(_duration);
  }

  @override
  Future<void> play() async {
    playCount++;
    _isPlaying = true;
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    pauseCount++;
    _isPlaying = false;
    _playing.add(false);
  }

  @override
  Future<void> stop() => pause();

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    _pos.add(position);
  }

  @override
  Future<void> setLooping(bool looping) async {
    this.looping = looping;
  }

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  bool get playing => _isPlaying;

  @override
  Stream<Duration> get positionStream => _pos.stream;

  @override
  Stream<Duration?> get durationStream => _dur.stream;

  @override
  Stream<bool> get playingStream => _playing.stream;

  Future<void> dispose() async {
    await _pos.close();
    await _dur.close();
    await _playing.close();
  }
}

MusicDefaultTrack _kongshan() => const MusicDefaultTrack(
      song: MusicSong(
        id: 1,
        name: '空山•野马',
        artists: ['术数研习'],
      ),
      url: 'https://example.test/kongshan.mp3',
      level: 'exhigh',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ComprehensiveInsights.debugReset();
  });

  test('版本号与更新日志包含 2.4.3 记录', () {
    expect(kAppBuildNumber, greaterThanOrEqualTo(2000036));
    expect(kChangelog.any((e) => e.version == '2.4.3'), isTrue);
  });

  test('MusicDefaultTrack 解析 song 与 url/level', () {
    final track = MusicDefaultTrack.fromJson({
      'song': {
        'id': 88,
        'name': '空山•野马',
        'artists': [
          {'name': '术数研习'},
        ],
      },
      'url': '/api/music/stream?token=abc',
      'level': 'exhigh',
    });
    expect(track.song.name, '空山•野马');
    expect(track.song.artistText, '术数研习');
    expect(track.url, contains('/api/music/stream?token=abc'));
    expect(track.level, 'exhigh');
  });

  test('默认播放空山野马，手动暂停后回前台不重播，切后台自动停', () async {
    final audio = FakeMusicAudioBackend();
    addTearDown(audio.dispose);
    final player = MusicPlayerController.forTest(
      audio: audio,
      fetchDefault: () async => _kongshan(),
    );
    addTearDown(player.dispose);

    await player.ensureDefaultTrackAutoPlay();
    expect(player.current?.name, '空山•野马');
    expect(player.playing, isTrue);
    expect(player.isDefaultTrack, isTrue);
    expect(audio.looping, isTrue);
    expect(audio.playCount, 1);

    await player.toggle();
    expect(player.userPaused, isTrue);
    expect(player.playing, isFalse);

    player.handleAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(player.playing, isFalse);
    expect(audio.playCount, 1);

    final audio2 = FakeMusicAudioBackend();
    addTearDown(audio2.dispose);
    final player2 = MusicPlayerController.forTest(
      audio: audio2,
      fetchDefault: () async => _kongshan(),
    );
    addTearDown(player2.dispose);
    await player2.ensureDefaultTrackAutoPlay();
    expect(player2.playing, isTrue);

    for (final state in [
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.detached,
    ]) {
      if (!player2.playing) {
        player2.handleAppLifecycleState(AppLifecycleState.resumed);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(player2.playing, isTrue, reason: '回到前台应续播');
      player2.handleAppLifecycleState(state);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(player2.playing, isFalse, reason: '$state 应立刻停播');
      expect(player2.userPaused, isFalse);
    }
  });

  test('三盘共振雷达五维齐全且缓存命中', () {
    final first = buildTripleResonance(_jia, now: DateTime(2026, 12, 27));
    expect(first.axes, hasLength(5));
    expect(first.axes.map((e) => e.label).toList(), kRadarAxes);
    for (final a in first.axes) {
      expect(a.score, inInclusiveRange(0, 100));
    }
    expect(first.consensus, isNotEmpty);
    expect(first.divergence, isNotEmpty);
    expect(first.toPlainText(), contains('三盘共振'));
    final hits = ComprehensiveInsights.debugRadarHits;
    final second = buildTripleResonance(_jia, now: DateTime(2026, 12, 27));
    expect(ComprehensiveInsights.debugRadarHits, hits + 1);
    expect(identical(first, second), isTrue);
  });

  test('今日决策罗盘覆盖六个事项', () {
    const matters = DecisionMatter.values;
    expect(matters.map((e) => e.label).toList(), [
      '谈合作',
      '签合同',
      '表白约会',
      '求职面试',
      '投资理财',
      '远行搬迁',
    ]);
    for (final m in matters) {
      final report = buildDecisionCompass(
        birth: _jia,
        matter: m,
        date: DateTime(2026, 12, 27),
      );
      expect(report.score, inInclusiveRange(0, 100));
      expect(report.seal, isNotEmpty);
      expect(report.bestHour, isNotEmpty);
      expect(report.direction, isNotEmpty);
      expect(report.advice, isNotEmpty);
      expect(report.pitfall, isNotEmpty);
    }
    final first = buildDecisionCompass(
      birth: _jia,
      matter: DecisionMatter.cooperate,
      date: DateTime(2026, 12, 27),
    );
    final hits = ComprehensiveInsights.debugCompassHits;
    final second = buildDecisionCompass(
      birth: _jia,
      matter: DecisionMatter.cooperate,
      date: DateTime(2026, 12, 27),
    );
    expect(ComprehensiveInsights.debugCompassHits, hits + 1);
    expect(identical(first, second), isTrue);
  });

  test('未来十年大运节点含机遇年或稳守年', () {
    final report = buildDecadeOutlook(_jia, now: DateTime(2026, 12, 27));
    expect(report.years, hasLength(10));
    expect(report.years.first.year, 2026);
    expect(report.years.last.year, 2035);
    expect(
      report.years.any((e) => e.kind == DecadeNodeKind.opportunity) ||
          report.years.any((e) => e.kind == DecadeNodeKind.steady),
      isTrue,
    );
    for (final y in report.years) {
      expect(y.ganZhi, isNotEmpty);
      expect(y.score, inInclusiveRange(0, 100));
      expect(y.advice, isNotEmpty);
      expect(y.kindLabel, anyOf('机遇年', '稳守年'));
    }
    final hits = ComprehensiveInsights.debugDecadeHits;
    final again = buildDecadeOutlook(_jia, now: DateTime(2026, 12, 27));
    expect(ComprehensiveInsights.debugDecadeHits, hits + 1);
    expect(identical(report, again), isTrue);
  });

  testWidgets('综合页空态提示三盘合参，有盘后渲染雷达罗盘与十年节点', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const ComprehensivePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('先有一张命盘'), findsOneWidget);

    final state = AppState();
    await state.rememberBirth(_jia);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const ComprehensivePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.byKey(const ValueKey('comp-expand-compare')));
    await tester.tap(find.byKey(const ValueKey('comp-expand-compare')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('三盘共振 · 命理雷达'), findsOneWidget);
    expect(find.text('今日决策罗盘 · 问事速断'), findsOneWidget);
    expect(find.text('人生大运关键节点速览'), findsOneWidget);
    expect(find.text('谈合作'), findsOneWidget);
    expect(find.text('签合同'), findsOneWidget);
    expect(find.text('表白约会'), findsOneWidget);
    expect(find.byType(ResonanceRadarChart), findsOneWidget);
    expect(find.text('一键复制报告'), findsOneWidget);
    expect(find.text('带入 AI 深度合参'), findsOneWidget);

    await Scrollable.ensureVisible(tester.element(find.text('投资理财')), alignment: 0.5); await tester.pump();
    await tester.tap(find.text('投资理财'));
    await tester.pump();
    expect(find.textContaining('黄金时辰'), findsOneWidget);

    await tester.ensureVisible(find.text('人生大运关键节点速览'));
    final startYear = '${DateTime.now().year}';
    Scrollable.ensureVisible(tester.element(find.text(startYear).last), alignment: 0.5); await tester.pump();
    await tester.tap(find.text(startYear).last);
    await tester.pump();
    expect(find.textContaining('动能'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('带入合参问题只预填，不自动开始解读', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const ChartPage(
            initial: _jia,
            initialAsk: '请合参三盘共振',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('已带入合参问题'), findsOneWidget);
    expect(find.text('开始排盘'), findsOneWidget);
    expect(find.byKey(const ValueKey('interpret-progress-card')), findsNothing);
    expect(find.textContaining('当前模式：'), findsNothing);
  });

  testWidgets('音乐页展示默认背景曲且展示积分试听提醒、无下载', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const MusicPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('空山•野马'), findsOneWidget);
    expect(find.text('搜索会消耗少量积分，具体以页面显示为准 · 仅支持在线试听'), findsOneWidget);
    expect(find.textContaining('下载'), findsNothing);
    expect(find.byIcon(Icons.download), findsNothing);
  });
}
