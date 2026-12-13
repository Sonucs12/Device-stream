import 'dart:io';

import 'package:path/path.dart' as p;

/// What a host shares: one folder, or a few chosen files. It maps client paths
/// to real paths and refuses anything else.
class PathGuard {
  PathGuard._(this._root, this._files);

  /// Null when sharing chosen files.
  final String? _root;

  /// The chosen files by the name clients see.
  final Map<String, String> _files;

  static Future<PathGuard> folder(String folder) async =>
      PathGuard._(await Directory(folder).resolveSymbolicLinks(), const {});

  static Future<PathGuard> files(List<String> paths) async {
    final files = <String, String>{};
    for (final path in paths) {
      final base = p.basenameWithoutExtension(path);
      final extension = p.extension(path);
      var name = p.basename(path);
      for (var i = 2; files.containsKey(name); i++) {
        name = '$base ($i)$extension';
      }
      files[name] = await File(path).resolveSymbolicLinks();
    }
    return PathGuard._(null, files);
  }

  /// Returns null if [relative] is unsafe or does not exist.
  Future<String?> resolve(String relative) async {
    final root = _root;
    if (root == null) return _files[relative];

    final parts = relative.split('/').where((s) => s.isNotEmpty).toList();
    final unsafe = parts.any(
      (s) =>
          s == '.' ||
          s == '..' ||
          (Platform.isWindows && (s.contains(r'\') || s.contains(':'))),
    );
    if (unsafe) return null;

    final candidate = p.joinAll([root, ...parts]);
    try {
      final real = await File(candidate).resolveSymbolicLinks();
      return real == root || p.isWithin(root, real) ? real : null;
    } on FileSystemException {
      return null;
    }
  }

  /// The visible contents of a folder by name, or null if it does not exist.
  Future<Map<String, FileSystemEntity>?> children(String relative) async {
    if (_root == null) {
      if (relative.isNotEmpty) return null;
      return {for (final e in _files.entries) e.key: File(e.value)};
    }
    final real = await resolve(relative);
    if (real == null || !await Directory(real).exists()) return null;
    return {
      await for (final item in Directory(real).list(followLinks: false))
        if (item is! Link && !p.basename(item.path).startsWith('.'))
          p.basename(item.path): item,
    };
  }
}
