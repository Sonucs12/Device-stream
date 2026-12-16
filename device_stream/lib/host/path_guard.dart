import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/shared_item.dart';

/// Exposes only selected roots. Mixed selections use a virtual directory.
class PathGuard {
  PathGuard._(this._root, this._files, this.displayItems, [this.selectedPaths = const {}]);
  // Local selection paths are never exposed in the network file list.
  final Map<String, String> selectedPaths;
  final List<SharedItem> displayItems;
  final String? _root;
  final Map<String, FileSystemEntity> _files;

  static Future<PathGuard> folder(String folder) async {
    final name = p.basename(p.normalize(folder));
    return PathGuard._(await Directory(folder).resolveSymbolicLinks(), const {},
      List.unmodifiable([SharedItem(name.isEmpty ? folder : name, isDirectory: true)]));
  }

  static Future<PathGuard> files(List<String> paths) async {
    final files = <String, FileSystemEntity>{};
    final selected = <String, String>{};
    final seen = <String>{};
    for (final path in paths) {
      final type = await FileSystemEntity.type(path);
      if (type != FileSystemEntityType.file && type != FileSystemEntityType.directory) {
        throw FileSystemException('Selected item does not exist', path);
      }
      final directory = type == FileSystemEntityType.directory;
      final entity = directory ? Directory(path) : File(path);
      final real = await entity.resolveSymbolicLinks();
      if (!seen.add(Platform.isWindows ? real.toLowerCase() : real)) continue;
      final base = directory ? p.basename(path) : p.basenameWithoutExtension(path);
      final extension = directory ? '' : p.extension(path);
      var name = p.basename(path);
      for (var i = 2; files.keys.any((key) =>
          Platform.isWindows ? key.toLowerCase() == name.toLowerCase() : key == name); i++) {
        name = '$base ($i)$extension';
      }
      if (name.isEmpty) throw FileSystemException('Select a folder rather than a drive root', path);
      files[name] = directory ? Directory(real) : File(real);
      selected[name] = p.normalize(path);
    }
    return PathGuard._(null, files, List.unmodifiable([
      for (final entry in files.entries) SharedItem(entry.key, isDirectory: entry.value is Directory),
    ]), Map.unmodifiable(selected));
  }

  bool _safe(List<String> parts) => !parts.any((s) =>
      s == '.' || s == '..' || (Platform.isWindows && (s.contains(r'\') || s.contains(':'))));

  Future<String?> _within(String root, List<String> parts) async {
    try {
      final real = await File(p.joinAll([root, ...parts])).resolveSymbolicLinks();
      return real == root || p.isWithin(root, real) ? real : null;
    } on FileSystemException {
      return null;
    }
  }

  Future<String?> resolve(String relative) async {
    final parts = relative.split('/').where((s) => s.isNotEmpty).toList();
    if (!_safe(parts)) return null;
    final root = _root;
    if (root != null) return _within(root, parts);
    if (parts.isEmpty) return null;
    final item = _files[parts.first];
    if (item == null) return null;
    if (item is Directory) return _within(item.path, parts.skip(1).toList());
    return parts.length == 1 ? item.path : null;
  }

  Future<Map<String, FileSystemEntity>?> children(String relative) async {
    if (_root == null && relative.isEmpty) return Map.of(_files);
    final real = await resolve(relative);
    if (real == null || !await Directory(real).exists()) return null;
    return {
      await for (final item in Directory(real).list(followLinks: false))
        if (item is! Link && !p.basename(item.path).startsWith('.'))
          p.basename(item.path): item,
    };
  }
}
