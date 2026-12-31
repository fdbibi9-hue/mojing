/// 安装包更新提示。
///
/// 通过检查新版本的结果弹出。安卓可以在应用内下载 APK，核对完整后打开安装；
/// iOS 会先尝试唤起已安装的签名工具，没有的话就在应用内下载 IPA，再弹出系统分享面板。
/// 中途断开后再次下载会接着上次的进度。也可以改用系统浏览器打开下载页。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/tokens.dart';
import '../remote/api_client.dart';
import 'apk_downloader.dart';
import 'app_updater.dart';

/// 显示安装包更新弹窗；同一版本由调用方决定是否自动提醒。
Future<void> showCodeUpdateDialog(
  BuildContext context,
  UpdateManifest manifest,
) async {
  await AppUpdater.instance.markCodePrompted(manifest.codeVersion);
  final current = await AppUpdater.instance.installedCodeVersion();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: MjColors.modalBarrier,
    builder: (_) =>
        CodeUpdateDialog(manifest: manifest, currentVersion: current),
  );
}

class CodeUpdateDialog extends StatefulWidget {
  const CodeUpdateDialog({
    super.key,
    required this.manifest,
    required this.currentVersion,
  });

  final UpdateManifest manifest;
  final String currentVersion;

  @override
  State<CodeUpdateDialog> createState() => _CodeUpdateDialogState();
}

class _CodeUpdateDialogState extends State<CodeUpdateDialog> {
  bool _opening = false;
  bool _downloading = false;
  double? _progress;
  String? _error;
  File? _ready;

  bool get _isIos => Platform.isIOS;

  String get _downloadUrl {
    if (_isIos) {
      final ipa = widget.manifest.inAppIosUrl ?? widget.manifest.iosIpaUrl?.trim();
      if (ipa != null && ipa.isNotEmpty) return ipa;
    }
    final apk = widget.manifest.apkUrl?.trim() ?? '';
    if (apk.isNotEmpty) return apk;
    return '$mjApiBase/download.html';
  }

  Future<void> _openBrowser() async {
    if (_opening || _downloading) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final ok = await launchUrl(
        Uri.parse(_downloadUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _opening = false;
          _error = '未能打开系统浏览器，请手动访问官网下载页。';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _error = '未能打开系统浏览器，请手动访问官网下载页。';
      });
    }
  }

  Future<void> _downloadInApp() async {
    if (_isIos) {
      await _updateIos();
      return;
    }
    final url = widget.manifest.inAppApkUrl;
    if (url == null) {
      await _openBrowser();
      return;
    }
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _error = null;
      _progress = null;
    });
    try {
      final result = await ApkDownloader.download(
        url: url,
        version: widget.manifest.codeVersion,
        expectedSha256: widget.manifest.inAppApkSha256,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _progress = (total != null && total > 0) ? received / total : null;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _ready = result.file;
        _progress = 1;
      });
      await _install();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = '下载没有完成。可以再点一次「立即更新」，会接着上次的进度继续下载。';
      });
    }
  }

  Future<void> _updateIos() async {
    final url = widget.manifest.inAppIosUrl ??
        widget.manifest.iosIpaUrl?.trim();
    if (url == null || url.isEmpty) {
      await _openBrowser();
      return;
    }
    if (_downloading) return;
    try {
      final launched = await tryLaunchIosSigner(url);
      if (launched != null) {
        if (!mounted) return;
        Navigator.of(context).pop();
        return;
      }
    } catch (_) {
      // 没有装常见签名工具，或唤起失败：改在应用内下载 IPA。
    }
    if (!mounted) return;
    setState(() {
      _downloading = true;
      _error = null;
      _progress = null;
    });
    try {
      final result = await ApkDownloader.download(
        url: url,
        version: widget.manifest.codeVersion,
        expectedSha256: widget.manifest.inAppIosSha256,
        fileExtension: 'ipa',
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _progress = (total != null && total > 0) ? received / total : null;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _ready = result.file;
        _progress = 1;
      });
      await _shareIos();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = '下载没有完成。可以再点一次「立即更新」，会接着上次的进度继续下载。';
      });
    }
  }

  Future<void> _shareIos() async {
    final file = _ready;
    if (file == null) return;
    try {
      await ApkDownloader.shareIosIpa(file);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '没能打开系统分享。可以再点一次，或改在浏览器打开下载页。';
      });
    }
  }

  Future<void> _install() async {
    final file = _ready;
    if (file == null) return;
    if (_isIos) {
      await _shareIos();
      return;
    }
    try {
      final ok = await ApkDownloader.install(file);
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _error = '请先允许墨荆安装应用，然后再点「安装」。';
        });
        await ApkDownloader.openInstallSettings();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '没能打开安装界面，可以改在浏览器打开下载页。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.manifest;
    final notes = m.notes.trim().isEmpty ? '优化体验，修复已知问题。' : m.notes.trim();
    final versionText = m.codeVersion.isEmpty ? '新版本' : 'v${m.codeVersion}';
    final percent = _progress == null ? '' : ' ${(_progress! * 100).clamp(0, 100).toStringAsFixed(0)}%';
    final primaryLabel = _ready != null
        ? (_isIos ? '分享安装包' : '安装')
        : _downloading
            ? '正在下载$percent'
            : '立即更新';
    final hint = _isIos
        ? '点「立即更新」会先尝试打开你手机上已安装的签名工具直接安装。如果还没有这类工具，就会在应用内下载安装包，下完后弹出系统分享面板，交给签名工具或「文件」。下载中断后可以接着下，下载完成后会检查文件是否完整。也可以改在浏览器打开下载页。'
        : '点「立即更新」会在应用内下载。下载中断后可以接着下，下载完成后会检查文件是否完整，再开始安装。覆盖安装会保留原有数据。';
    final browserLabel = _isIos ? '在浏览器打开下载页' : '用浏览器下载';
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: MjGrid.s5),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        decoration: BoxDecoration(
          color: MjColors.inkRaised,
          borderRadius: BorderRadius.circular(MjRadius.outer),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.45)),
          boxShadow: [
            BoxShadow(
              color: MjColors.shadowWarm,
              blurRadius: 32,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'APP UPDATE / 新版本',
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: 9,
                letterSpacing: 1.8,
                color: MjColors.goldLine,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '发现新版本',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 24,
                letterSpacing: 1.2,
                color: MjColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.pill),
                    color: MjColors.goldBright.withValues(alpha: 0.12),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    versionText,
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 11,
                      color: MjColors.goldBright,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  widget.currentVersion.isEmpty ? '' : '当前 v${widget.currentVersion}',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Text(
                  notes,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    height: 1.8,
                    color: MjColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              hint,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.65,
                color: MjColors.textMuted,
              ),
            ),
            if (_downloading) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _progress,
                color: MjColors.goldBright,
                backgroundColor: MjColors.surfaceSubtle,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 11.5,
                  color: MjColors.error,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: _downloading ? null : () => Navigator.of(context).pop(),
                  child: Text(
                    '稍后',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: (_opening || _downloading) ? null : _openBrowser,
                  child: Text(
                    browserLabel,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: (_opening || _downloading)
                      ? null
                      : (_ready != null ? _install : _downloadInApp),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MjColors.goldBright,
                    foregroundColor: MjColors.textOnGold,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(MjRadius.pill),
                    ),
                  ),
                  child: Text(
                    primaryLabel,
                    style: const TextStyle(
                      fontFamily: MjFont.sans,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
