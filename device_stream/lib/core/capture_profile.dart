/// How hard a screen source works. Level 0 is the sharpest and fastest, level 2
/// the lightest. The sender moves between levels as the viewer keeps up or not.
class CaptureProfile {
  const CaptureProfile(this.quality, this.maxSide, this.interval);

  final int quality;
  final int maxSide;
  final Duration interval;

  static const levels = [
    CaptureProfile(65, 1280, Duration(milliseconds: 66)),
    CaptureProfile(55, 1280, Duration(milliseconds: 100)),
    CaptureProfile(45, 960, Duration(milliseconds: 150)),
  ];
  static const start = 1;

  static CaptureProfile of(int level) => levels[level.clamp(0, levels.length - 1)];
}
