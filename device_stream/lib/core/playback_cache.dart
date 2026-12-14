/// The demuxer caches compressed packets, not decoded video frames.
const int mib = 1024 * 1024;

/// Choose a bounded forward cache from the actual file and available memory.
/// A high bitrate can need more cache even if the picture is only 720p.
/// Unknown metadata starts at the normal 32 MiB limit.
int playbackCacheMiB({
  required bool audio,
  required int memoryCapMiB,
  int? width,
  int? height,
  int fileBytes = 0,
  Duration duration = Duration.zero,
}) {
  final cap = memoryCapMiB <= 16 ? 16 : memoryCapMiB < 64 ? 32 : 64;
  if (audio || cap == 16) return 16;
  final seconds = duration.inMilliseconds / 1000.0;
  final bitrate = seconds > 0 && fileBytes > 0
      ? fileBytes * 8 / seconds
      : 0.0;
  final pixels = (width ?? 0) * (height ?? 0);
  final highDemand = pixels >= 2560 * 1440 || bitrate >= 25000000;
  if (highDemand && cap == 64) return 64;
  return 32;
}
