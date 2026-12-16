import 'dart:io';

import 'package:path/path.dart' as p;

/// Display metadata captured when the user chooses a share. No filesystem
/// lookups are needed during widget builds or scrolling.
class SharedItem {
  const SharedItem(this.name, {required this.isDirectory});

  final String name;
  final bool isDirectory;

  static String _name(String path) {
    final name = p.basename(p.normalize(path));
    return name.isEmpty ? path : name;
  }

  static Future<List<SharedItem>> describe(String folder, List<String> files) async {
    if (files.isEmpty) {
      return folder.isEmpty ? const [] : [SharedItem(_name(folder), isDirectory: true)];
    }
    return List.unmodifiable(await Future.wait(files.map((path) async =>
      SharedItem(_name(path), isDirectory: await FileSystemEntity.isDirectory(path)))));
  }
}
