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
  '.oga': 'audio/ogg',
  '.opus': 'audio/opus',
  '.wma': 'audio/x-ms-wma',
  '.aif': 'audio/aiff',
  '.aiff': 'audio/aiff',
  '.alac': 'audio/alac',
  '.amr': 'audio/amr',
  '.mka': 'audio/x-matroska',
  '.ac3': 'audio/ac3',
  '.mp2': 'audio/mpeg',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.bmp': 'image/bmp',
  '.pdf': 'application/pdf',
  '.txt': 'text/plain',
  '.doc': 'application/msword',
  '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.xls': 'application/vnd.ms-excel',
  '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  '.ppt': 'application/vnd.ms-powerpoint',
  '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  '.zip': 'application/zip',
};

String mimeTypeFor(String name) =>
    _types[p.extension(name).toLowerCase()] ?? 'application/octet-stream';

bool isSubtitle(String name) => const {'.srt', '.vtt', '.ass', '.ssa'}
    .contains(p.extension(name).toLowerCase());

/// Files that could run code. They are never opened from inside the app,
/// because they came from another device.
bool isRunnable(String name) => const {
      '.apk', '.appx', '.bat', '.cmd', '.com', '.cpl', '.exe', '.hta', '.jar',
      '.js', '.jse', '.lnk', '.msc', '.msi', '.msix', '.pif', '.ps1', '.reg',
      '.scf', '.scr', '.url', '.vbe', '.vbs', '.wsf',
    }.contains(p.extension(name).toLowerCase());

MediaKind mediaKindFor(String name) {
  final type = mimeTypeFor(name);
  if (type.startsWith('video/')) return MediaKind.video;
  if (type.startsWith('audio/')) return MediaKind.audio;
  if (type.startsWith('image/')) return MediaKind.image;
  return MediaKind.other;
}
