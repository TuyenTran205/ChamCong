import 'dart:convert';
import 'dart:io';

import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AppVersionInfo {
  final String versionName;
  final int versionCode;

  const AppVersionInfo({
    required this.versionName,
    required this.versionCode,
  });

  String get displayLabel => 'v$versionName ($versionCode)';
}

class ReleaseUpdateInfo {
  final String tagName;
  final String versionLabel;
  final String releaseNotes;
  final String apkDownloadUrl;
  final String htmlUrl;
  final int? apkSizeBytes;

  const ReleaseUpdateInfo({
    required this.tagName,
    required this.versionLabel,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.htmlUrl,
    this.apkSizeBytes,
  });
}

enum ApkInstallResult {
  launchedInstaller,
  permissionRequired,
  failed,
}

class AppUpdateService {
  static const String githubOwner = 'TuyenTran205';
  static const String githubRepo = 'ChamCong';
  static const MethodChannel _channel = MethodChannel('com.chamcong/app_updater');

  static const AppVersionInfo _fallbackVersion = AppVersionInfo(
    versionName: '1.0.1',
    versionCode: 2,
  );

  static Future<AppVersionInfo> getInstalledVersion() async {
    if (kIsWeb || !Platform.isAndroid) return _fallbackVersion;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getVersionInfo');
      if (raw == null) return _fallbackVersion;
      final name = (raw['versionName'] as String?)?.trim();
      final code = (raw['versionCode'] as num?)?.toInt();
      if (name == null || name.isEmpty || code == null) return _fallbackVersion;
      return AppVersionInfo(versionName: name, versionCode: code);
    } catch (_) {
      return _fallbackVersion;
    }
  }

  /// Parses tags like "v1.0.2+3", "1.0.2", or "v1.2.0-beta" into [major, minor, patch] + optional build.
  static ({List<int> parts, int? build}) parseVersionTag(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final buildSplit = cleaned.split('+');
    final versionCore = buildSplit.first.split('-').first.trim();
    final parts = versionCore
        .split('.')
        .map((segment) => int.tryParse(segment.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    final build = buildSplit.length > 1 ? int.tryParse(buildSplit[1].trim()) : null;
    return (parts: parts, build: build);
  }

  static bool isVersionNewer(
    String remoteTag,
    String currentVersion, {
    int currentBuild = 0,
  }) {
    final remote = parseVersionTag(remoteTag);
    final current = parseVersionTag(currentVersion);
    final maxLen = remote.parts.length > current.parts.length
        ? remote.parts.length
        : current.parts.length;

    for (var i = 0; i < maxLen; i++) {
      final r = i < remote.parts.length ? remote.parts[i] : 0;
      final c = i < current.parts.length ? current.parts[i] : 0;
      if (r != c) return r > c;
    }
    if (remote.build != null && currentBuild > 0) {
      return remote.build! > currentBuild;
    }
    return false;
  }

  static Future<ReleaseUpdateInfo?> checkLatestRelease() async {
    final installed = await getInstalledVersion();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'Timekeeping-Android-App');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;

      final bodyText = await utf8.decoder.bind(res).join();
      final json = jsonDecode(bodyText) as Map<String, dynamic>;
      final tagName = (json['tag_name'] as String?)?.trim() ?? '';
      if (tagName.isEmpty) return null;

      if (!isVersionNewer(
        tagName,
        installed.versionName,
        currentBuild: installed.versionCode,
      )) {
        return null;
      }

      final assets = (json['assets'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();
      Map<String, dynamic>? apkAsset;
      for (final a in assets) {
        final name = ((a['name'] as String?) ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkAsset = a;
          break;
        }
      }
      if (apkAsset == null) return null;

      final downloadUrl = (apkAsset['browser_download_url'] as String?)?.trim() ?? '';
      if (downloadUrl.isEmpty) return null;

      final parsed = parseVersionTag(tagName);
      final cleanLabel = parsed.parts.take(3).join('.');
      return ReleaseUpdateInfo(
        tagName: tagName,
        versionLabel: cleanLabel,
        releaseNotes: ((json['body'] as String?) ?? '').trim(),
        apkDownloadUrl: downloadUrl,
        htmlUrl: ((json['html_url'] as String?) ?? '').trim(),
        apkSizeBytes: (apkAsset['size'] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<ApkInstallResult> downloadAndInstallApk(
    ReleaseUpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return ApkInstallResult.failed;

    try {
      final canInstall =
          await _channel.invokeMethod<bool>('canRequestPackageInstalls') ?? false;
      if (!canInstall) {
        await _channel.invokeMethod<bool>('requestInstallPermission');
        return ApkInstallResult.permissionRequired;
      }

      final tempRoot = await getTemporaryDirectory();
      final updatesDir = Directory(p.join(tempRoot.path, 'updates'));
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }

      final safeName = info.tagName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final apkFile = File(p.join(updatesDir.path, 'timekeeping_$safeName.apk'));
      if (await apkFile.exists()) {
        await apkFile.delete();
      }

      final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
      try {
        final req = await client.getUrl(Uri.parse(info.apkDownloadUrl));
        req.headers.set(HttpHeaders.userAgentHeader, 'Timekeeping-Android-App');
        req.followRedirects = true;
        final res = await req.close().timeout(const Duration(seconds: 60));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          return ApkInstallResult.failed;
        }

        final total = res.contentLength > 0 ? res.contentLength : (info.apkSizeBytes ?? 0);
        var received = 0;
        final sink = apkFile.openWrite();
        await for (final chunk in res) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
        await sink.close();

        if (!await apkFile.exists() || await apkFile.length() == 0) {
          return ApkInstallResult.failed;
        }

        final launched = await _channel.invokeMethod<bool>(
              'installApk',
              {'path': apkFile.path},
            ) ??
            false;
        return launched ? ApkInstallResult.launchedInstaller : ApkInstallResult.failed;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return ApkInstallResult.failed;
    }
  }
}

Future<void> showAppUpdateDialog(BuildContext context, ReleaseUpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _AppUpdateDialog(info: info),
  );
}

class _AppUpdateDialog extends StatefulWidget {
  final ReleaseUpdateInfo info;

  const _AppUpdateDialog({required this.info});

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _statusMessage;

  Future<void> _startUpdate() async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _statusMessage = null;
    });
    final res = await AppUpdateService.downloadAndInstallApk(
      widget.info,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    if (!mounted) return;

    setState(() {
      _downloading = false;
      switch (res) {
        case ApkInstallResult.launchedInstaller:
          Navigator.of(context).pop();
        case ApkInstallResult.permissionRequired:
          _statusMessage =
              'Vui lòng bật quyền "Cho phép cài ứng dụng từ nguồn này" cho Timekeeping rồi bấm Tải & Cập nhật lại.';
        case ApkInstallResult.failed:
          _statusMessage =
              'Không thể tải bản cập nhật lúc này. Hãy kiểm tra mạng và thử lại.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final sizeMb = widget.info.apkSizeBytes != null
        ? ' (${(widget.info.apkSizeBytes! / (1024 * 1024)).toStringAsFixed(1)} MB)'
        : '';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: glass.primaryLight,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(LucideIcons.download, size: 19, color: glass.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Đã có bản mới ${widget.info.tagName}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: glass.foreground,
                        ),
                      ),
                      Text(
                        'Cập nhật trực tiếp · Giữ nguyên dữ liệu$sizeMb',
                        style: TextStyle(fontSize: 12, color: glass.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(
                    widget.info.releaseNotes,
                    style: TextStyle(fontSize: 13, color: glass.foreground, height: 1.45),
                  ),
                ),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: _progress > 0 ? _progress : null,
                backgroundColor: glass.neutralBg,
                valueColor: AlwaysStoppedAnimation<Color>(glass.primary),
                minHeight: 6,
                borderRadius: BorderRadius.circular(999),
              ),
              const SizedBox(height: 6),
              Text(
                _progress > 0
                    ? 'Đang tải gói cài đặt: ${(_progress * 100).round()}%'
                    : 'Đang kết nối GitHub Releases...',
                style: TextStyle(fontSize: 12, color: glass.muted),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _statusMessage!,
                style: TextStyle(fontSize: 12.5, color: glass.warning),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Để sau',
                    variant: AppButtonVariant.outline,
                    onPressed: _downloading ? null : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: _downloading ? 'Đang tải...' : 'Tải & Cập nhật',
                    icon: LucideIcons.download,
                    variant: AppButtonVariant.primary,
                    onPressed: _downloading ? null : _startUpdate,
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
