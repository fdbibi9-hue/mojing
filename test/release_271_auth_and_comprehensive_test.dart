/// v2.7.1：版本号、升级数据继承、登录过期平滑重登、综合页吸顶跳转与折叠细节。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/core/api_config.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/comprehensive_page.dart';
import 'package:mojing_app/remote/auth_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/widgets/ink_paper.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _keepEmail = 'keep@example.com';

const _sampleBirth = BirthInfo(
  year: 1996,
  month: 5,
  day: 18,
  hour: 10,
  gender: 'male',
  name: '小荆',
);

Map<String, Object> _legacyLocalData() => {
      'mj.history': jsonEncode([
        {
          'y': 1990,
          'm': 5,
          'd': 17,
          'h': 5,
          'g': 'male',
          'n': '青木',
        },
      ]),
      'mj.lastBirth': jsonEncode({
        'y': 1990,
        'm': 5,
        'd': 17,
        'h': 5,
        'g': 'male',
        'n': '青木',
      }),
      'mj.themeStyle': 'light',
      'mj.readingFontScale': 1.15,
      'mj.eyeCareMode': true,
      'mj.glassFxLevel': 50,
      'mj.almanacPersonKey': '1990-5-17-5-male',
      'mj.lastUserEmail': _keepEmail,
    };

class _SessionAuthApi extends AuthApi {
  bool meExpired = true;

  @override
  Future<MjUser?> me(String token) async {
    if (meExpired) {
      throw MjApiException(401, '/me', 'expired');
    }
    return const MjUser(id: 'u1', email: _keepEmail, points: 12);
  }

  @override
  Future<({String token, String? refreshToken})> refresh(
    String refreshToken,
  ) async {
    throw MjApiException(401, '/refresh', 'expired');
  }

  @override
  Future<({String token, MjUser? user, String? refreshToken})> login({
    required String email,
    required String password,
    String? token,
  }) async {
    meExpired = false;
    return (
      token: 'fresh-token',
      refreshToken: 'fresh-rt',
      user: const MjUser(id: 'u1', email: _keepEmail, nickname: '青木', points: 12),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MjColors.apply(MjThemeStyle.ink);
  });

  test('版本号为 2.7.2 / 2000051，更新日志顶部同步', () {
    expect(kAppVersion, '2.7.2');
    expect(kAppBuildNumber, 2000051);
    expect(kChangelog.first.version, '2.7.2');
    expect(kChangelog.first.date, '2026-12-30');
  });

  test('升级后本地排盘、设置与上次邮箱完整保留', () async {
    SharedPreferences.setMockInitialValues(_legacyLocalData());
    final state = AppState();
    await state.bootstrap();

    expect(state.history, isNotEmpty);
    expect(state.history.first.name, '青木');
    expect(state.history.first.year, 1990);
    expect(state.lastBirth?.year, 1990);
    expect(state.lastBirth?.name, '青木');
    expect(state.themeStyle, MjThemeStyle.light);
    expect(state.readingFontScale, 1.15);
    expect(state.eyeCareMode, isTrue);
    expect(state.manualGlassFxLevel, 50);
    expect(state.almanacPersonKey, '1990-5-17-5-male');
    expect(state.lastUserEmail, _keepEmail);
  });

  test('token 失效后平滑提示过期且不丢本地数据，重新登录后恢复会话', () async {
    SharedPreferences.setMockInitialValues({
      ..._legacyLocalData(),
      'mj.token': 'stale-token',
      'mj.refreshToken': 'stale-refresh',
      'mj.cachedUser': jsonEncode({
        'id': 'u1',
        'email': _keepEmail,
        'nickname': '青木',
        'points': 88,
      }),
    });
    final auth = _SessionAuthApi();
    final state = AppState(auth: auth);
    await state.bootstrap();
    await state.refreshUser();

    expect(state.isLoggedIn, isFalse);
    expect(state.sessionExpired, isTrue);
    expect(state.lastUserEmail, _keepEmail);
    expect(state.history, isNotEmpty);
    expect(state.history.first.name, '青木');
    expect(state.lastBirth?.year, 1990);
    expect(state.themeStyle, MjThemeStyle.light);
    expect(state.readingFontScale, 1.15);
    expect(state.eyeCareMode, isTrue);
    expect(state.manualGlassFxLevel, 50);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mj.token'), isNull);
    expect(prefs.getString('mj.history'), isNotEmpty);
    expect(prefs.getString('mj.lastUserEmail'), _keepEmail);
    expect(prefs.getString('mj.themeStyle'), 'light');

    await state.login(email: _keepEmail, password: 'secret-pass');
    expect(state.isLoggedIn, isTrue);
    expect(state.sessionExpired, isFalse);
    expect(state.user?.email, _keepEmail);
    expect(state.history.first.name, '青木');
    expect(state.lastBirth?.year, 1990);
    expect(state.themeStyle, MjThemeStyle.light);
  });

  testWidgets('综合页吸顶快捷跳转胶囊可切换高亮，次要细节可展开收起', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 1200 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = AppState();
    await state.rememberBirth(_sampleBirth);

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

    expect(find.byKey(const ValueKey('comp-jump-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-today')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-fortune')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-talent')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-career')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-love')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-health')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-lucky')), findsOneWidget);
    expect(find.byKey(const ValueKey('comp-jump-compare')), findsOneWidget);
    expect(find.text('运势'), findsWidgets);
    expect(find.text('性格'), findsWidgets);
    expect(find.text('事业'), findsWidgets);
    expect(find.text('感情'), findsWidgets);
    expect(find.text('健康'), findsWidgets);
    expect(find.text('开运'), findsWidgets);
    expect(find.text('对照'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('comp-jump-talent')));
    await tester.pump();
    final talent = tester.widget<MjInkCapsule>(
      find.byKey(const ValueKey('comp-jump-talent')),
    );
    expect(talent.active, isTrue);
    final fortune = tester.widget<MjInkCapsule>(
      find.byKey(const ValueKey('comp-jump-fortune')),
    );
    expect(fortune.active, isFalse);

    expect(find.text('展开更多细节'), findsWidgets);
    expect(find.byKey(const ValueKey('comp-expand-fortune')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('comp-expand-fortune')));
    await tester.tap(find.byKey(const ValueKey('comp-expand-fortune')));
    await tester.pump();
    expect(find.text('收起细节'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('comp-expand-fortune')));
    await tester.pump();
    expect(find.text('收起细节'), findsNothing);
    expect(find.text('展开更多细节'), findsWidgets);
  });
}
