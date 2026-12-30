import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 应用内下载安装包：支持断点续传，下载完成后核对文件指纹。
class ApkDownloadResult {
  const ApkDownloadResult({required this.file, required this.sha256});
  final File file;
  final String sha256;
}

class ApkDownloader {
  static const _channel = MethodChannel('mojing/apk_install');

  static Future<Directory> _dir() async {
    final root = await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'apk-update'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<ApkDownloadResult> download({
    required String url,
    required String version,
    String? expectedSha256,
    void Function(int received, int? total)? onProgress,
  }) async {
    final dir = await _dir();
    final safe = version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final part = File(p.join(dir.path, 'mojing-$safe.apk.part'));
    final done = File(p.join(dir.path, 'mojing-$safe.apk'));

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
}
