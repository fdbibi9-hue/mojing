/// 服务器接口层。
///
/// 架构分工（2026-12-13 定稿）：
/// - **服务器提供**：音乐、AI 模型与解读、知识库资料、v4.0 数据集
/// - **本地实现**：排盘引擎、全部 UI 与交互、账户界面、本地缓存
///
/// 所有远程能力都收敛到 `lib/remote/`，
/// 页面只依赖这里的接口，不直接写 URL——换域名或加签名不牵动页面。
library;

import 'dart:convert';
import 'dart:io';

import '../app_version.dart';
import '../core/api_config.dart';

export '../core/api_config.dart'
    show mjApiBase, isMjApiConfigured, MjApiNotConfiguredException, MjApiException;

/// 统一的 HTTP 客户端。
///
/// **为什么要显式带 Referer**：
/// 服务端 `/api/music/*` 有同源门禁——要求 Origin 或 Referer 至少存在一个
/// 且主机属于本站，两者都缺会被判为脚本调用直接拒绝。Flutter 的
/// `HttpClient` 默认两个头都不带，不补就会被 403。
class MjHttp {
  MjHttp._();

  static final MjHttp instance = MjHttp._();

  HttpClient? _client;

  HttpClient get _c => _client ??= HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..idleTimeout = const Duration(seconds: 15);

  /// 当前登录态 token。由 [AppState] 在登录 / 退出 / 启动恢复时写入。
  /// 调用方未显式传 token 时，出站请求自动带上 `x-auth-token`。
  String? sessionToken;

  /// 测试用：覆盖 [mjApiBase]。生产代码保持 null。
  String? baseUrlOverride;

  String get _apiBase =>
      (baseUrlOverride != null && baseUrlOverride!.isNotEmpty)
          ? baseUrlOverride!
          : mjApiBase;

  /// access token 过期时由 [AppState] 注入的续期逻辑。
  /// 返回新 token；失败返回 null。HTTP 层不会清登录态。
  Future<String?> Function()? onUnauthorized;

  String? _resolveToken(String? token) {
    if (token != null && token.isNotEmpty) return token;
    final session = sessionToken;
    if (session != null && session.isNotEmpty) return session;
    return null;
  }

  static bool _isSessionRefreshExcluded(String path) {
    return path.contains('/auth/refresh') ||
        path.contains('/auth/email/login') ||
        path.contains('/auth/email/register') ||
        path.contains('/auth/logout');
  }

  bool _usedCurrentSessionToken(String? token) {
    final session = sessionToken;
    if (session == null || session.isEmpty) return false;
    if (token != null && token.isNotEmpty) return token == session;
    return true;
  }

  bool _shouldRefreshOn401({
    required String path,
    required String? token,
    String? bearer,
  }) {
    if (onUnauthorized == null) return false;
    if (bearer != null && bearer.isNotEmpty) return false;
    if (_isSessionRefreshExcluded(path)) return false;
    return _usedCurrentSessionToken(token);
  }

  /// 401 且带的是当前登录 token 时续期并重试一次。续期失败不改登录态。
  Future<String> _withUnauthorizedRetry({
    required String path,
    required String? token,
    String? bearer,
    required Future<String> Function(String? effectiveToken) send,
  }) async {
    try {
      return await send(_resolveToken(token));
    } on MjApiException catch (e) {
      if (e.statusCode != 401 ||
          !_shouldRefreshOn401(path: path, token: token, bearer: bearer)) {
        rethrow;
      }
      final fresh = await onUnauthorized!.call();
      if (fresh == null || fresh.isEmpty) rethrow;
      return await send(fresh);
    }
  }

  /// 移动网络（尤其 5G 切换、阅读邮件后返回）偶尔会复用已被对端关闭的
  /// keep-alive 连接，Dart 会抛 `Connection closed before full header was
  /// received`，页面就误报「网络不可用」。这里把连接类异常统一重连重试一次。
  Future<T> _withReconnect<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on SocketException {
      await _reconnect();
      return await run();
    } on HandshakeException {
      await _reconnect();
      return await run();
    } on HttpException {
      await _reconnect();
      return await run();
    }
  }

  Future<void> _reconnect() async {
    _client?.close(force: true);
    _client = null;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  /// 测试用：丢掉缓存的 HttpClient，下次请求按当前 [HttpOverrides] 新建。
  void resetClientForTest() {
    _client?.close(force: true);
    _client = null;
  }

  Map<String, String> _headers({String? token, bool withReferer = true, String? requestId, String? bearer}) => {
        'Accept': 'application/json, text/plain, */*',
        if (withReferer) ...{
          // 同源门禁需要：Referer 指向本站
          'Referer': '$_apiBase/',
          'Origin': _apiBase,
        },
        if (token != null && token.isNotEmpty) 'x-auth-token': token,
        if (requestId != null && requestId.isNotEmpty) 'x-request-id': requestId,
        if (bearer != null && bearer.isNotEmpty) 'authorization': 'Bearer $bearer',
        'User-Agent': kUserAgent,
      };

  /// GET JSON。
  Future<dynamic> getJson(
    String path, {
    Map<String, String>? query,
    String? token,
    String? requestId,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    if (!isMjApiConfigured) throw const MjApiNotConfiguredException();
    final uri = Uri.parse('$_apiBase$path').replace(queryParameters: query);
    final result = await _withUnauthorizedRetry(
      path: path,
      token: token,
      send: (effectiveToken) => _withReconnect(() async {
        final req = await _c.getUrl(uri).timeout(timeout);
        // 认证接口一次性连接，避免切后台读邮件回来后复用失效连接。
        if (path.startsWith('/api/auth/')) req.persistentConnection = false;
        _headers(token: effectiveToken, requestId: requestId)
            .forEach(req.headers.set);
        final res = await req.close().timeout(timeout);
        final body = await res.transform(utf8.decoder).join();
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw MjApiException(res.statusCode, path, body);
        }
        return body;
      }),
    );
    if (result.isEmpty) return null;
    return jsonDecode(result);
  }

  /// POST JSON，返回原始响应文本（不 jsonDecode）。
  ///
  /// 给 SSE 流式端点用（/api/heming、/api/shushu/ziwei-buqua）——
  /// 它们的响应体是 `data: {...}` 逐行拼接，不是合法 JSON。
  Future<String> postText(
    String path, {
    Object? body,
    String? token,
    String? requestId,
    Duration timeout = const Duration(seconds: 120),
    void Function(String accumulated)? onData,
  }) async {
    if (!isMjApiConfigured) throw const MjApiNotConfiguredException();
    return _withUnauthorizedRetry(
      path: path,
      token: token,
      send: (effectiveToken) async {
        final uri = Uri.parse('$_apiBase$path');
        final req = await _c.postUrl(uri).timeout(timeout);
        _headers(token: effectiveToken, requestId: requestId)
            .forEach(req.headers.set);
        req.headers.contentType = ContentType.json;
        if (body != null) {
          req.add(utf8.encode(jsonEncode(body)));
        }
        final res = await req.close().timeout(timeout);
        // 逐块读取 SSE 正文：AI 解读页据此实时展示进度条与预计等待时间。
        final sb = StringBuffer();
        await for (final chunk in res.transform(utf8.decoder)) {
          sb.write(chunk);
          onData?.call(sb.toString());
        }
        final text = sb.toString();
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw MjApiException(res.statusCode, path, text);
        }
        return text;
      },
    );
  }

  /// POST JSON。
  Future<dynamic> postJson(
    String path, {
    Object? body,
    String? token,
    String? requestId,
    String? bearer,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    if (!isMjApiConfigured) throw const MjApiNotConfiguredException();
    final uri = Uri.parse('$_apiBase$path');
    final text = await _withUnauthorizedRetry(
      path: path,
      token: token,
      bearer: bearer,
      send: (effectiveToken) => _withReconnect(() async {
        final req = await _c.postUrl(uri).timeout(timeout);
        if (path.startsWith('/api/auth/')) req.persistentConnection = false;
        _headers(
          token: effectiveToken,
          requestId: requestId,
          bearer: bearer,
        ).forEach(req.headers.set);
        req.headers.contentType = ContentType.json;
        if (body != null) {
          req.add(utf8.encode(jsonEncode(body)));
        }
        final res = await req.close().timeout(timeout);
        final t = await res.transform(utf8.decoder).join();
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw MjApiException(res.statusCode, path, t);
        }
        return t;
      }),
    );
    if (text.isEmpty) return null;
    return jsonDecode(text);
  }
}
