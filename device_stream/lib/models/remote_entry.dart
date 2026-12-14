import '../core/media_types.dart';

/// A file or folder shared by a host. [path] is relative to the shared root
/// and always uses forward slashes.
class RemoteEntry {
  const RemoteEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.size = 0,
    this.modified = 0,
    this.transferOffer = false,
  });

  factory RemoteEntry.fromJson(Map<String, dynamic> json, {bool transferOffer = false}) => RemoteEntry(
        name: json['name'] as String,
        path: json['path'] as String,
        isDirectory: json['dir'] as bool,
        size: json['size'] as int,
        modified: json['modified'] as int,
        transferOffer: transferOffer,
      );

  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final int modified;
  final bool transferOffer;

  MediaKind get kind => mediaKindFor(name);

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        'dir': isDirectory,
        'size': size,
        'modified': modified,
      };
}
