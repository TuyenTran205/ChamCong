import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

enum BackupSaveStatus { saved, cancelled, failed }

class BackupFileService {
  static const MethodChannel _channel = MethodChannel('com.chamcong/backup_files');

  /// Opens Android SAF "Save As" picker so the backup .json is stored outside
  /// the app sandbox (e.g. Downloads / Google Drive) and survives uninstalls.
  static Future<BackupSaveStatus> saveBackupToDeviceStorage({
    required String fileName,
    required String jsonContent,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      return BackupSaveStatus.failed;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('saveJsonFile', {
        'fileName': fileName,
        'content': jsonContent,
      });
      if (ok == true) return BackupSaveStatus.saved;
      return BackupSaveStatus.cancelled;
    } catch (_) {
      return BackupSaveStatus.failed;
    }
  }

  /// Opens Android SAF file picker to read a previously exported .json file.
  static Future<String?> pickBackupFromDeviceStorage() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('openJsonFile');
    } catch (_) {
      return null;
    }
  }

  /// Shares an actual .json file instead of huge raw text so receivers never truncate it.
  static Future<void> shareBackupAsFile({
    required String fileName,
    required String jsonContent,
  }) async {
    if (kIsWeb) {
      await SharePlus.instance.share(ShareParams(text: jsonContent, subject: fileName));
      return;
    }
    final tempDir = await getTemporaryDirectory();
    final outFile = File(p.join(tempDir.path, fileName));
    await outFile.writeAsString(jsonContent, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(outFile.path, mimeType: 'application/json')],
        subject: fileName,
      ),
    );
  }
}
