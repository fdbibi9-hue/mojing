import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// 应用内下载安装包：支持断点续传，下载完成后核对文件指纹。
class ApkDownloadResult {
  const ApkDownloadResult({required this.file, required this.sha256});
  final File file;
  final String sha256;
}

/// iOS 常见自签 / 第三方安装工具，按唤起优先级排列。
///
/// 每项为 `(显示名, 唤起前缀)`，前缀后面拼接 `Uri.encodeComponent(ipaUrl)`。
const List<(String, String)> kIosSignerSchemes = [
  ('TrollStore', 'apple-magnifier://install?url='),
  ('SideStore', 'sidestore://install?url='),
  ('AltStore', 'altstore://install?url='),
  ('轻松签', 'esign://install?url='),
  ('全能签', 'gbox://install?url='),
  ('Feather', 'feather://install?url='),
];

/// 把自签工具 scheme 前缀与 IPA 直链拼成可唤起的 URI。
String buildIosSignerUri(String schemePrefix, String ipaUrl) =>
    '$schemePrefix${Uri.encodeComponent(ipaUrl)}';

/// 在 iOS 上按 [kIosSignerSchemes] 顺序尝试唤起已安装的自签工具。
///
/// 成功返回工具名；非 iOS、或都未安装 / 唤起失败时返回 `null`。
Future<String?> tryLaunchIosSigner(String ipaUrl) async {
  if (!Platform.isIOS) return null;
  for (final entry in kIosSignerSchemes) {
    final uri = Uri.parse(buildIosSignerUri(entry.$2, ipaUrl));
    try {
      if (!await canLaunchUrl(uri)) continue;
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (ok) return entry.$1;
    } catch (_) {
      // 当前工具不可用，试下一个
    }
  }
  return null;
}

class ApkDownloader {
  static const _channel = MethodChannel('mojing/apk_install');
  static const _iosChannel = MethodChannel('com.mojing.app/installer');

  static Future<Directory> _dir() async {
    final root = await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'apk-update'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _safeExtension(String fileExtension) {
    final ext = fileExtension
        .trim()
        .replaceFirst(RegExp(r'^\.'), '')
        .replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
    return ext.isEmpty ? 'apk' : ext;
  }

  static Future<ApkDownloadResult> download({
    required String url,
    required String version,
    String? expectedSha256,
    void Function(int received, int? total)? onProgress,
    String fileExtension = 'apk',
  }) async {
    final dir = await _dir();
    final safe = version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final ext = _safeExtension(fileExtension);
    final part = File(p.join(dir.path, 'mojing-$safe.$ext.part'));
    final done = File(p.join(dir.path, 'mojing-$safe.$ext'));

    if (await done.exists()) {
      final digest = await _sha(done);
      if (expectedSha256 == null ||
          expectedSha256.isEmpty ||
          digest == expectedSha256.toLowerCase()) {
        return ApkDownloadResult(file: done, sha256: digest);
      }
      await done.delete();
    }

    var offset = 0;
    if (await part.exists()) {
      offset = await part.length();
    }

    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      if (offset > 0) {
        req.headers['Range'] = 'bytes=$offset-';
      }
      final res = await client.send(req).timeout(const Duration(minutes: 8));
      if (res.statusCode == 416) {
        if (await part.exists()) await part.delete();
        offset = 0;
        return download(
          url: url,
          version: version,
          expectedSha256: expectedSha256,
          onProgress: onProgress,
          fileExtension: fileExtension,
        );
      }
      if (res.statusCode != 200 && res.statusCode != 206) {
        throw HttpException('下载失败（${res.statusCode}）');
      }
      final resume = res.statusCode == 206 && offset > 0;
      if (!resume) offset = 0;
      final sink = part.openWrite(
        mode: resume ? FileMode.append : FileMode.write,
      );
      var received = offset;
      final totalHeader = res.contentLength;
      final total = totalHeader == null
          ? null
          : (resume ? offset + totalHeader : totalHeader);
      try {
        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } finally {
      client.close();
    }

    final digest = await _sha(part);
    final expect = (expectedSha256 ?? '').trim().toLowerCase();
    if (expect.isNotEmpty && digest != expect) {
      await part.delete();
      throw const FormatException('安装包校验没有通过，已删除，请重新下载。');
    }
    if (await done.exists()) await done.delete();
    await part.rename(done.path);
    return ApkDownloadResult(file: done, sha256: digest);
  }

  static Future<String> _sha(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// 打开系统安装界面。返回 false 表示需要先允许安装未知应用。
  static Future<bool> install(File file) async {
    if (!Platform.isAndroid) return false;
    final ok = await _channel.invokeMethod<bool>('install', {'path': file.path});
    return ok ?? false;
  }

  static Future<void> openInstallSettings() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openInstallSettings');
  }

  /// 拉起 iOS 系统分享面板，把已下载的 IPA 交给签名工具或「文件」。
  static Future<void> shareIosIpa(File file) async {
    if (!Platform.isIOS) return;
    await _iosChannel.invokeMethod<void>('shareFile', {'path': file.path});
  }
}
