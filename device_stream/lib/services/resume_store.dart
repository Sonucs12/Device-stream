import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Remembers where each video or song was stopped.
class ResumeStore {
  ResumeStore._();

  static final instance = ResumeStore._();
  static const _limit = 200;

  final _positions = <String, int>{};
  bool _loaded = false;

  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(p.join(directory.path, 'positions.json'));
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final data = jsonDecode(await (await _file()).readAsString());
      for (final entry in (data as Map<String, dynamic>).entries) {
        _positions.putIfAbsent(entry.key, () => entry.value as int);
      }
    } catch (_) {
      // Nothing saved yet.
    }
  }

  Duration position(String key) =>
      Duration(milliseconds: _positions[key] ?? 0);

  void remember(String key, Duration position, Duration total) {
    _positions.remove(key);
    // A finished file starts from the beginning next time.
    final finished =
        total > Duration.zero && total - position < const Duration(seconds: 5);
    if (!finished && position > const Duration(seconds: 5)) {
      _positions[key] = position.inMilliseconds;
    }
    while (_positions.length > _limit) {
      _positions.remove(_positions.keys.first);
    }
  }

  Future<void> save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_positions));
    } catch (_) {
      // Positions are a convenience only.
    }
  }
}
