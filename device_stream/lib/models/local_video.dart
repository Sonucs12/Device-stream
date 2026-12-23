import 'package:path/path.dart' as p;

/// A video stored on this phone.
class LocalVideo {
  const LocalVideo({
    required this.id,
    required this.name,
    required this.path,
    required this.duration,
    required this.size,
    required this.modified,
  });

  factory LocalVideo.fromMap(Map<Object?, Object?> map) => LocalVideo(
        id: (map['id'] as num).toInt(),
        name: map['name'] as String,
        path: map['path'] as String,
        duration: Duration(milliseconds: (map['duration'] as num).toInt()),
        size: (map['size'] as num).toInt(),
        modified: (map['modified'] as num).toInt(),
      );

  final int id;
  final String name;
  final String path;
  final Duration duration;
  final int size;

  /// Seconds since 1970.
  final int modified;

  String get folderPath => p.dirname(path);
}

/// The videos that sit in one folder.
class LocalFolder {
  const LocalFolder({required this.path, required this.videos, required this.newest});

  final String path;
  final List<LocalVideo> videos;

  /// Seconds since 1970 of the newest video in the folder.
  final int newest;

  String get name => p.basename(path);
}
