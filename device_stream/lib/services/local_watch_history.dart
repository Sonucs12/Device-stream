import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'app_support_directory.dart';

/// Where a local video was stopped.
class LocalWatchEntry {
  const LocalWatchEntry({
    required this.path,
    required this.position,
    required this.duration,
    required this.at,
    required this.finished,
  });

  final String path;
  final Duration position;
  final Duration duration;
  final DateTime at;
  final bool finished;

  /// From 0 to 1.
  double get progress {
    if (finished) return 1;
    if (duration <= Duration.zero) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }
}

/// Remembers the play time of videos from this phone, newest first.
class LocalWatchHistory extends ChangeNotifier {
  LocalWatchHistory._();

  static final instance = LocalWatchHistory._();
  static const _limit = 60;

  final _entries = <String, LocalWatchEntry>{};
  Future<void>? _loading;
  bool _dirty = false;

  Future<File> _file() async {
    final directory = await appSupportDirectory();
    return File(p.join(directory.path, 'local_watch.json'));
  }

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    try {
      final data = jsonDecode(await (await _file()).readAsString());
      for (final row in (data as List<dynamic>)) {
        final map = row as Map<String, dynamic>;
        final path = map['path'] as String;
        _entries.putIfAbsent(
          path,
          () => LocalWatchEntry(
            path: path,
            position: Duration(milliseconds: map['pos'] as int),
            duration: Duration(milliseconds: map['dur'] as int),
            at: DateTime.fromMillisecondsSinceEpoch(map['at'] as int),
            finished: map['done'] as bool,
          ),
        );
      }
      notifyListeners();
    } catch (_) {
      // Nothing saved yet.
    }
  }

  LocalWatchEntry? entry(String path) => _entries[path];

  Duration position(String path) => _entries[path]?.position ?? Duration.zero;

  /// Most recently played first.
  List<LocalWatchEntry> recent() {
    final list = _entries.values.toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    return list;
  }

  /// Called while a video plays. It does not rebuild any page; [flush] does.
  void update(String path, Duration position, Duration total) {
    final finished =
        total > Duration.zero && total - position < const Duration(seconds: 5);
    // A few seconds in is not worth listing.
    if (!finished && position <= const Duration(seconds: 5)) return;
    _entries.remove(path);
    _entries[path] = LocalWatchEntry(
      path: path,
      // A finished video starts from the beginning next time.
      position: finished ? Duration.zero : position,
      duration: total,
      at: DateTime.now(),
      finished: finished,
    );
    while (_entries.length > _limit) {
      final oldest = _entries.values.reduce((a, b) => a.at.isBefore(b.at) ? a : b);
      _entries.remove(oldest.path);
    }
    _dirty = true;
  }

  void forget(String path) {
    if (_entries.remove(path) == null) return;
    _dirty = true;
    flush();
  }

  Future<void> save() async {
    if (!_dirty) return;
    _dirty = false;
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode([
        for (final e in _entries.values)
          {
            'path': e.path,
            'pos': e.position.inMilliseconds,
            'dur': e.duration.inMilliseconds,
            'at': e.at.millisecondsSinceEpoch,
            'done': e.finished,
          },
      ]));
    } catch (_) {
      // The list is a convenience only.
    }
  }

  /// Saves and lets the pages show the new positions.
  void flush() {
    unawaited(save());
    // Pages may be closing right now, so wait until the frame is done.
    scheduleMicrotask(notifyListeners);
  }
}
