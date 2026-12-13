import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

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
    return Directory('/storage/emulated/0/Download/DeviceStream');
  }
  final base = await getDownloadsDirectory() ??
      await getApplicationDocumentsDirectory();
  return Directory(p.join(base.path, 'DeviceStream'));
}
