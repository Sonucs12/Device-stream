enum ScreenQuality { high, low }

/// Keep text sharp in High mode, reducing frame rate and JPEG quality before
/// resolution. Low mode explicitly trades resolution for smoother capture.
class CaptureProfile {
  const CaptureProfile(this.quality, this.maxSide, this.interval);

  final int quality;
  final int maxSide;
  final Duration interval;

  static const maxCaptureSide = 1920;
  static const levels = [
    CaptureProfile(90, maxCaptureSide, Duration(milliseconds: 33)),
    CaptureProfile(85, maxCaptureSide, Duration(milliseconds: 50)),
    CaptureProfile(80, maxCaptureSide, Duration(milliseconds: 80)),
    CaptureProfile(70, 1280, Duration(milliseconds: 33)),
    CaptureProfile(65, 1120, Duration(milliseconds: 50)),
    CaptureProfile(55, 960, Duration(milliseconds: 80)),
  ];
  static const start = 1;
  static const tiers = 3;

  static int offset(ScreenQuality mode) => mode == ScreenQuality.high ? 0 : tiers;
  static int index(ScreenQuality mode, int tier) => offset(mode) + tier.clamp(0, tiers - 1);
  static CaptureProfile of(int level) => levels[level.clamp(0, levels.length - 1)];
}
