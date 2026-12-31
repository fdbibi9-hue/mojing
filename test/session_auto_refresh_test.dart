/// access token 过期后，业务请求 401 应自动 refresh 并重试一次。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/core/api_config.dart';
import 'package:mojing_app/remote/api_client.dart';
import 'package:mojing_app/remote/auth_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _stale = 'stale-access';
const _fresh = 'fresh-access';
const _refresh = 'refresh-token';

class _CountingAuth extends AuthApi {
  _CountingAuth({this.gate});

  final Completer<void>? gate;
  int refreshCount = 0;

  @override
  Future<MjUser?> me(String token) async =>
      const MjUser(id: 'u1', email: 'user@example.com', points: 1);

  @override
  Future<MjRewards?> rewards(String token) async => null;

  @override
  Future<double> points(String token) async => 1;

  @override
  Future<({String token, String? refreshToken})> refresh(
    String refreshToken,
  ) async {
    refreshCount++;
    final wait = gate;
    if (wait != null) await wait.future;
    return (token: _fresh, refreshToken: 'rt-2');
  }
}

Future<HttpServer> _startServer({
  required int Function(HttpRequest req) statusFor,
  Map<String, int>? hits,
  List<String>? tokensSeen,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    if (hits != null) {
      hits[req.uri.path] = (hits[req.uri.path] ?? 0) + 1;
    }
    final token = req.headers.value('x-auth-token');
    if (token != null) tokensSeen?.add(token);
    try {
      await req.drain();
      final code = statusFor(req);
      req.response.statusCode = code;
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        code >= 200 && code < 300
            ? jsonEncode({'ok': true})
            : jsonEncode({'message': 'unauthorized'}),
      );
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = 500;
        await req.response.close();
      } catch (_) {}
    }
  });
  return server;
}

void _useServer(HttpServer server) {
  MjHttp.instance.baseUrlOverride = 'http://127.0.0.1:${server.port}';
}

Matcher _status(int code) => isA<MjApiException>().having(
      (e) => e.statusCode,
      'statusCode',
      code,
    );

/// Flutter 的 TestWidgetsFlutterBinding 会把 HttpClient 换成永远 400 的 mock。
/// 本套件要用本地 HttpServer，所以装回真实客户端。
class _RealHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _RealHttpOverrides();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = _RealHttpOverrides();
    MjHttp.instance
      ..resetClientForTest()
      ..sessionToken = null
      ..onUnauthorized = null
      ..baseUrlOverride = null;
  });

  tearDown(() {
    MjHttp.instance
      ..resetClientForTest()
      ..sessionToken = null
      ..onUnauthorized = null
      ..baseUrlOverride = null;
  });

  test('401 后续期成功并重试成功', () async {
    var refreshCount = 0;
    final tokensSeen = <String>[];
    final server = await _startServer(
      tokensSeen: tokensSeen,
      statusFor: (req) {
        final token = req.headers.value('x-auth-token');
        return token == _fresh ? 200 : 401;
      },
    );
    addTearDown(() => server.close(force: true));
    _useServer(server);

    MjHttp.instance.sessionToken = _stale;
    MjHttp.instance.onUnauthorized = () async {
      refreshCount++;
      return _fresh;
    };

    final get = await MjHttp.instance.getJson(
      '/api/interpret',
      token: _stale,
    );
    expect(get, {'ok': true});

    final post = await MjHttp.instance.postJson(
      AuthPaths.checkIn,
      token: _stale,
    );
    expect(post, {'ok': true});

    final text = await MjHttp.instance.postText(
      '/api/interpret',
      token: _stale,
    );
    expect(jsonDecode(text), {'ok': true});

    expect(refreshCount, 3);
    expect(tokensSeen, [_stale, _fresh, _stale, _fresh, _stale, _fresh]);
    expect(MjHttp.instance.sessionToken, _stale);
  });

  test('续期失败时仍抛 401，且 HTTP 层不清登录态', () async {
    var refreshCount = 0;
    final server = await _startServer(
      statusFor: (_) => 401,
    );
    addTearDown(() => server.close(force: true));
    _useServer(server);

    MjHttp.instance.sessionToken = _stale;
    MjHttp.instance.onUnauthorized = () async {
      refreshCount++;
      return null;
    };

    await expectLater(
      MjHttp.instance.getJson('/api/interpret', token: _stale),
      throwsA(_status(401)),
    );
    await expectLater(
      MjHttp.instance.postJson(AuthPaths.checkIn, token: _stale),
      throwsA(_status(401)),
    );
    expect(refreshCount, 2);
    expect(MjHttp.instance.sessionToken, _stale);
  });

  test('并发 401 只续期一次', () async {
    SharedPreferences.setMockInitialValues({
      'mj.token': _stale,
      'mj.refreshToken': _refresh,
    });
    final gate = Completer<void>();
    final auth = _CountingAuth(gate: gate);
    final server = await _startServer(
      statusFor: (req) {
        final token = req.headers.value('x-auth-token');
        if (token == _fresh) return 200;
        return 401;
      },
    );
    addTearDown(() => server.close(force: true));
    _useServer(server);

    final state = AppState(auth: auth);
    await state.bootstrap();
    await state.refreshUser();
    expect(state.token, _stale);
    expect(MjHttp.instance.sessionToken, _stale);

    final first = MjHttp.instance.getJson('/api/interpret', token: _stale);
    final second = MjHttp.instance.postJson(
      AuthPaths.checkIn,
      token: _stale,
    );
    final third = MjHttp.instance.getJson(
      AuthPaths.ledger,
      token: _stale,
    );

    final started = DateTime.now();
    while (auth.refreshCount == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (DateTime.now().difference(started) > const Duration(seconds: 3)) {
        fail('refresh 未被调用');
      }
    }
    // 再等一会儿，让另外两个 401 也打到续期回调、挂上同一个 Future。
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(auth.refreshCount, 1);
    gate.complete();

    final results = await Future.wait([first, second, third]);
    expect(results, everyElement({'ok': true}));
    expect(auth.refreshCount, 1);
    expect(state.token, _fresh);
    expect(MjHttp.instance.sessionToken, _fresh);
    expect(state.isLoggedIn, isTrue);
  });

  test('登录接口 401/422 不触发续期', () async {
    var refreshCount = 0;
    final server = await _startServer(
      statusFor: (req) {
        if (req.uri.path.contains('/auth/email/login')) return 401;
        if (req.uri.path.contains('/auth/email/register')) return 422;
        return 500;
      },
    );
    addTearDown(() => server.close(force: true));
    _useServer(server);

    MjHttp.instance.sessionToken = _stale;
    MjHttp.instance.onUnauthorized = () async {
      refreshCount++;
      return _fresh;
    };

    await expectLater(
      MjHttp.instance.postJson(
        AuthPaths.login,
        body: {'email': 'a@b.c', 'password': 'secret'},
      ),
      throwsA(_status(401)),
    );
    await expectLater(
      MjHttp.instance.postJson(
        AuthPaths.register,
        body: {
          'email': 'a@b.c',
          'password': 'secret12',
          'inviteCode': 'ABCD',
          'captchaToken': 't',
          'captchaAnswer': '1',
        },
      ),
      throwsA(_status(422)),
    );
    expect(refreshCount, 0);
    expect(MjHttp.instance.sessionToken, _stale);
  });
}
