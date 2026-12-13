import 'dart:io';

import 'package:path/path.dart' as p;

/// Maps client paths to real paths and refuses anything outside the root.
class PathGuard {
  PathGuard._(this.root);

  final String root;

  static Future<PathGuard> create(String folder) async =>
      PathGuard._(await Directory(folder).resolveSymbolicLinks());

  /// Returns null if [relative] is unsafe or does not exist.
  Future<String?> resolve(String relative) async {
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
}
