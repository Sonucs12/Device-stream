import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/app_settings.dart';

class SettingsStore {
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(p.join(directory.path, 'settings.json'));
  }

  Future<AppSettings> load(AppSettings defaults) async {
    try {
      final text = await (await _file()).readAsString();
      return AppSettings.fromJson(
        jsonDecode(text) as Map<String, dynamic>,
        defaults,
      );
    } catch (_) {
      return defaults;
    }
  }

  Future<void> save(AppSettings settings) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(settings.toJson()));
  }
}
