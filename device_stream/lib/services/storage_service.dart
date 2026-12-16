import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'android_bridge.dart';

const phoneStorageRoot = '/storage/emulated/0';

/// Asks Android for folder access. Other platforms need no permission.
Future<bool> ensureStorageAccess() async {
  if (!Platform.isAndroid) return true;
  // Android 11 and newer.
  if (await Permission.manageExternalStorage.request().isGranted) return true;
  // Android 10 and older.
  return Permission.storage.request().isGranted;
}

Future<Directory> downloadDirectory() async {
  if (Platform.isAndroid) {
    return Directory('$phoneStorageRoot/Download/DeviceStream');
  }
  final base = await getDownloadsDirectory() ??
      await getApplicationDocumentsDirectory();
  return Directory(p.join(base.path, 'DeviceStream'));
}

/// The chosen files. On Android they are read where they are, so even large
/// videos are ready at once.
Future<List<String>> pickFilesToSend(FileType type) async {
  if (!Platform.isAndroid) {
    final picked = await FilePicker.pickFiles(type: type, allowMultiple: true);
    return [for (final file in picked) file.path].whereType<String>().toList();
  }
  // Without this access Android only lets the app copy the files first.
  await ensureStorageAccess();
  return AndroidBridge.pickFiles(switch (type) {
    FileType.image => 'image/*',
    FileType.video => 'video/*',
    FileType.audio => 'audio/*',
    _ => '*/*',
  });
}
