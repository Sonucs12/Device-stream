/// Measures how fast a number of bytes grows, smoothed so it does not jump.
class TransferSpeed {
  final _clock = Stopwatch()..start();
  int _lastBytes = 0;
  int _lastMillis = 0;
  double _perSecond = 0;

  /// Bytes per second. Call with the bytes done so far whenever the screen
  /// is drawn; it only measures again after about a second.
  double read(int bytes) {
    final now = _clock.elapsedMilliseconds;
    final elapsed = now - _lastMillis;
    if (elapsed >= 800) {
      final moved = (bytes - _lastBytes).clamp(0, bytes);
      final current = moved * 1000 / elapsed;
      _perSecond = _perSecond == 0 ? current : _perSecond * 0.5 + current * 0.5;
      _lastBytes = bytes;
      _lastMillis = now;
    }
    return _perSecond;
  }
}
