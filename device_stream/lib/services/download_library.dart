import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/media_types.dart';
import 'android_bridge.dart';
import 'storage_service.dart';

/// A finished download kept on this device.
class SavedFile {
  const SavedFile(this.file, this.size, this.modified);

  final File file;
  final int size;
  final DateTime modified;

  String get name => p.basename(file.path);
}

/// Lists saved files, newest first.
Future<List<SavedFile>> listDownloads() async {
  final result = <SavedFile>[];
  try {
    final directory = await downloadDirectory();
    if (!await directory.exists()) return result;
    await for (final item in directory.list(followLinks: false)) {
      if (item is! File) continue;
      final name = p.basename(item.path);
      if (name.startsWith('.') || name.endsWith('.part')) continue;
      final stat = await item.stat();
      result.add(SavedFile(item, stat.size, stat.modified));
    }
  } on FileSystemException {
    // Storage permission has not been given yet.
  }
  result.sort((a, b) => b.modified.compareTo(a.modified));
  return result;
}

/// Opens a saved file or returns an error message.
Future<String?> openDownload(String path) async {
  final runnable = isRunnable(path);
  if (Platform.isAndroid) {
    if (runnable) return 'For safety, open this file from your Files app.';
    return await AndroidBridge.openFile(path)
        ? null
        : 'No app on this phone can open this file.';
  }
  // Open Explorer directly; never execute the selected file.
  try {
    await Process.start(
      'explorer.exe',
      [runnable ? p.dirname(path) : path],
      mode: ProcessStartMode.detached,
    );
    return null;
  } on ProcessException {
    return 'Could not open this file in the default Windows app.';
  }
}

/// Android's share sheet. Returns a message if it could not be shown.
Future<String?> shareDownload(String path) async =>
    await AndroidBridge.shareFile(path) ? null : 'Could not share this file.';

/// Reveal the file on Windows or its folder on Android.
Future<String?> showDownloadInFolder(String path) async {
  if (Platform.isAndroid) {
    return await AndroidBridge.showInFolder(path)
        ? null : 'Your file manager cannot open this folder directly.';
  }
  if (!Platform.isWindows) return 'Open this folder in your file manager.';
  try {
    await Process.start(
      'explorer.exe',
      ['/select,$path'],
      mode: ProcessStartMode.detached,
    );
    return null;
  } on ProcessException {
    return 'Could not open the folder.';
  }
}
