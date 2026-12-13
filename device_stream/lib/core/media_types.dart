import 'package:path/path.dart' as p;

enum MediaKind { video, audio, image, other }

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
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.bmp': 'image/bmp',
};

String mimeTypeFor(String name) =>
    _types[p.extension(name).toLowerCase()] ?? 'application/octet-stream';

bool isSubtitle(String name) => const {'.srt', '.vtt', '.ass', '.ssa'}
    .contains(p.extension(name).toLowerCase());

MediaKind mediaKindFor(String name) {
  final type = mimeTypeFor(name);
  if (type.startsWith('video/')) return MediaKind.video;
  if (type.startsWith('audio/')) return MediaKind.audio;
  if (type.startsWith('image/')) return MediaKind.image;
  return MediaKind.other;
}
