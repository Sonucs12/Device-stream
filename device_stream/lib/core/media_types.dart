import 'package:path/path.dart' as p;

enum MediaKind { video, audio, other }

const _types = <String, String>{
  '.mp4': 'video/mp4',
  '.m4v': 'video/mp4',
  '.mkv': 'video/x-matroska',
  '.webm': 'video/webm',
  '.avi': 'video/x-msvideo',
  '.mov': 'video/quicktime',
  '.mp3': 'audio/mpeg',
  '.m4a': 'audio/mp4',
  '.aac': 'audio/aac',
  '.flac': 'audio/flac',
  '.wav': 'audio/wav',
  '.ogg': 'audio/ogg',
};

String mimeTypeFor(String name) =>
    _types[p.extension(name).toLowerCase()] ?? 'application/octet-stream';

MediaKind mediaKindFor(String name) {
  final type = mimeTypeFor(name);
  if (type.startsWith('video/')) return MediaKind.video;
  if (type.startsWith('audio/')) return MediaKind.audio;
  return MediaKind.other;
}
