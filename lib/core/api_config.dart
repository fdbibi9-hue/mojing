/// 后端地址与远程调用异常——核心契约。
///
/// 放在 core 层，页面 / 音乐控制层只依赖异常与地址配置，
/// 不需要反向依赖 `remote/api_client.dart`；`api_client.dart` re-export 保持兼容。
library;

/// 后端服务根地址。
///
/// 本仓库不内置任何后端地址，需在构建时通过
/// `--dart-define=MJ_API=https://your-server.example` 指定你自己部署的服务；
/// 未配置时本地排盘等离线功能可正常使用，联网功能会提示「后端地址未配置」。
const String mjApiBase = String.fromEnvironment('MJ_API', defaultValue: '');

/// 是否已配置后端地址。
bool get isMjApiConfigured => mjApiBase.isNotEmpty;

/// 未配置后端地址时抛出，供页面显示可读提示。
class MjApiNotConfiguredException implements Exception {
  const MjApiNotConfiguredException();

  @override
  String toString() =>
      '后端地址未配置：请在构建时指定 --dart-define=MJ_API=https://your-server.example';
}

/// 接口异常。页面据此显示"重试"，不要静默吞掉。
/// 服务器返回非 2xx 时抛出。
class MjApiException implements Exception {
  MjApiException(this.statusCode, this.path, this.body);

  final int statusCode;
  final String path;
  final String body;

  /// 是否需要用户重新登录。仅 401 视为 token 失效；
  /// 403 可能来自风控、限流或 CDN，不能据此清空登录态。
  bool get needsAuth => statusCode == 401;

  /// 是否只是网络/服务器抖动，可重试
  bool get retryable => statusCode >= 500 || statusCode == 429;

  @override
  String toString() =>
      'MjApiException($statusCode) $path → ${body.length > 200 ? body.substring(0, 200) : body}';
}
