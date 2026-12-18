/// Live capture targets: up to 30, 20, or 12.5 FPS depending on the link.
/// Actual frame rate also depends on capture and encoding performance.
class CaptureProfile {
  const CaptureProfile(this.quality, this.maxSide, this.interval);

  final int quality;
  final int maxSide;
  final Duration interval;

  static const levels = [
    CaptureProfile(60, 1280, Duration(milliseconds: 33)),
    CaptureProfile(55, 1120, Duration(milliseconds: 50)),
    CaptureProfile(45, 960, Duration(milliseconds: 80)),
  ];
  static const start = 1;

  static CaptureProfile of(int level) => levels[level.clamp(0, levels.length - 1)];
}
