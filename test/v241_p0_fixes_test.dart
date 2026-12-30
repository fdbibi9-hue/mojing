/// v2.4.1 P0：正式服默认接入、登录态保护、覆盖安装恢复账号、解读改为手动开始。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/core/api_config.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/chart_page.dart';
import 'package:mojing_app/remote/auth_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/widgets/interpret_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingAuthApi extends AuthApi {
  _FailingAuthApi(this.error);

  final Object error;

  @override
  Future<MjUser?> me(String token) async => throw error;

  @override
  Future<MjRewards?> rewards(String token) async => throw error;

  @override
  Future<double> points(String token) async => throw error;

  @override
  Future<({String token, String? refreshToken})> refresh(
    String refreshToken,
  ) async => throw MjApiException(401, '/refresh', 'refresh failed');
}

Map<String, Object> _legacySession({String? cachedUser}) => {
  'mj.token': 'legacy-token',
  'mj.refreshToken': 'legacy-refresh',
  'mj.history': jsonEncode([
    {'y': 1990, 'm': 5, 'd': 17, 'h': 5, 'g': 'male'},
  ]),
  'mj.lastBirth': jsonEncode({'y': 1990, 'm': 5, 'd': 17, 'h': 5, 'g': 'male'}),
  if (cachedUser != null) 'mj.cachedUser': cachedUser,
};

const _cachedUserJson =
    '{"id":"u-legacy","email":"old@example.com","nickname":"老用户","points":88,"createdAt":"2026-01-01T00:00:00.000Z"}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('mjApiBase 默认非空且指向正式服务器', () {
    expect(mjApiBase, isNotEmpty);
    expect(mjApiBase, 'https://shushu.cyou');
    expect(isMjApiConfigured, isTrue);
  });

  test('needsAuth 仅在 401 时为 true，403 不得当作 token 失效', () {
    expect(MjApiException(401, '/me', 'expired').needsAuth, isTrue);
    expect(MjApiException(403, '/me', 'forbidden').needsAuth, isFalse);
    expect(MjApiException(429, '/me', 'rate').needsAuth, isFalse);
    expect(MjApiException(500, '/me', 'boom').needsAuth, isFalse);
  });

  test('覆盖安装后能从 mj.cachedUser 恢复老用户，且兼容旧键名', () async {
    SharedPreferences.setMockInitialValues(
      _legacySession(cachedUser: _cachedUserJson),
    );
    final state = AppState(
      auth: _FailingAuthApi(MjApiException(403, '/me', 'cdn')),
    );
    await state.bootstrap();
    expect(state.token, 'legacy-token');
    expect(state.isLoggedIn, isTrue);
    expect(state.user, isNotNull);
    expect(state.user!.id, 'u-legacy');
    expect(state.user!.email, 'old@example.com');
    expect(state.user!.nickname, '老用户');
    expect(state.points, 88);
    expect(state.history, isNotEmpty);
    expect(state.lastBirth?.year, 1990);
  });

  test('单字段损坏不得清空账号', () async {
    SharedPreferences.setMockInitialValues({
      ..._legacySession(cachedUser: _cachedUserJson),
      'mj.lastBirth': '{not-json',
      'mj.history': 'also-broken',
      'mj.glass': '{bad',
    });
    final state = AppState(auth: _FailingAuthApi(Exception('offline')));
    await state.bootstrap();
    expect(state.token, 'legacy-token');
    expect(state.user?.nickname, '老用户');
    expect(state.points, 88);
  });

  test('403 不会清空 token 与 user', () async {
    SharedPreferences.setMockInitialValues(
      _legacySession(cachedUser: _cachedUserJson),
    );
    final state = AppState(
      auth: _FailingAuthApi(MjApiException(403, '/me', 'waf')),
    );
    await state.bootstrap();
    await state.refreshUser();
    expect(state.token, 'legacy-token');
    expect(state.user?.email, 'old@example.com');
    expect(state.points, 88);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mj.token'), 'legacy-token');
    expect(prefs.getString('mj.cachedUser'), isNotEmpty);
  });

  test('网络异常不会清空 token 与 user', () async {
    SharedPreferences.setMockInitialValues(
      _legacySession(cachedUser: _cachedUserJson),
    );
    final state = AppState(auth: _FailingAuthApi(Exception('socket closed')));
    await state.bootstrap();
    await state.refreshUser();
    expect(state.token, 'legacy-token');
    expect(state.user?.nickname, '老用户');
    expect(state.points, 88);
  });

  test('登出时清理 mj.cachedUser', () async {
    SharedPreferences.setMockInitialValues(
      _legacySession(cachedUser: _cachedUserJson),
    );
    final state = AppState(
      auth: _FailingAuthApi(MjApiException(403, '/me', 'keep')),
    );
    await state.bootstrap();
    await state.logout();
    expect(state.token, isNull);
    expect(state.user, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mj.token'), isNull);
    expect(prefs.getString('mj.cachedUser'), isNull);
  });

  testWidgets('排盘页切换快速/完整模式不会自动触发 AI 解读请求', (tester) async {
    SharedPreferences.setMockInitialValues({});
    MjColors.apply(MjThemeStyle.ink);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    await state.bootstrap();
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const ChartPage(
            initial: BirthInfo(
              year: 1990,
              month: 5,
              day: 17,
              hour: 5,
              gender: 'male',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('开始排盘'));
    await tester.tap(find.text('开始排盘'));
    await tester.pumpAndSettle();
    expect(find.text('紫微斗数命盘'), findsOneWidget);

    await tester.ensureVisible(find.textContaining('开始快速解读'));
    expect(find.textContaining('开始快速解读'), findsOneWidget);
    expect(find.textContaining('当前模式：快速解读'), findsOneWidget);
    expect(find.text('解读需要登录'), findsNothing);
    expect(find.byKey(const ValueKey('interpret-progress-card')), findsNothing);
    expect(find.byType(InterpretResultCard), findsNothing);

    await tester.ensureVisible(find.textContaining('完整 ·'));
    await tester.tap(find.textContaining('完整 ·'));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前模式：完整解读'), findsOneWidget);
    expect(find.textContaining('开始完整解读'), findsOneWidget);
    expect(find.text('解读需要登录'), findsNothing);
    expect(find.byKey(const ValueKey('interpret-progress-card')), findsNothing);
    expect(find.byType(InterpretResultCard), findsNothing);

    await tester.tap(find.textContaining('快速 ·'));
    await tester.pumpAndSettle();
    expect(find.textContaining('开始快速解读'), findsOneWidget);
    expect(find.text('解读需要登录'), findsNothing);
    expect(find.byKey(const ValueKey('interpret-progress-card')), findsNothing);
  });
}
