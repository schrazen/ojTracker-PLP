import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Platform file-sharing and SAF `.json` picker wrapper for offline backups.
class BackupFileService {
  const BackupFileService();

  static const MethodChannel _channel =
      MethodChannel('com.personal.ojt.ojt_tracker/backup');

  /// Writes [jsonContent] to a dated `.json` file and opens the OS share sheet.
  Future<void> shareBackupJson(String jsonContent, {DateTime? now}) async {
    final stamp = DateFormat('yyyy-MM-dd').format(now ?? DateTime.now());
    final filename = 'ojTracker-backup-$stamp.json';
    final tempDir = await getTemporaryDirectory();
    final outFile = File(p.join(tempDir.path, filename));
    await outFile.writeAsString(jsonContent, flush: true);
    await Share.shareXFiles(
      <XFile>[XFile(outFile.path, mimeType: 'application/json')],
      text: filename,
    );
  }

  /// Launches Android SAF document picker and returns the selected file's UTF-8
  /// content, or `null` if cancelled or unsupported on the current platform.
  Future<String?> pickBackupJsonFromDevice() async {
    return _channel.invokeMethod<String>('pickBackupJson');
  }
}
