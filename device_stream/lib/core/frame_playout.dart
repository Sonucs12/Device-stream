import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

/// Live playback, not a video buffer. The first frame is displayed at once.
/// When frames arrive in a burst, retain only the newest and pace presentation
/// by the sender's cadence (at most one 40 ms interval). A slow connection
/// never builds a backlog of old screenshots.
class FramePlayout {
  FramePlayout({
    required this.onFrame,
    Duration Function()? clock,
    Timer Function(Duration wait, void Function() run)? schedule,
  }) : _schedule = schedule ?? Timer.new {
    final watch = Stopwatch()..start();
    _clock = clock ?? (() => watch.elapsed);
  }

  final void Function(Uint8List frame) onFrame;
  final Timer Function(Duration wait, void Function() run) _schedule;
  late final Duration Function() _clock;

  static const maxQueued = 1;
  static const maxPacingMs = 40;

  _Frame? _pending;
  int? _lastShownAt, _lastSource;
  int? _due;
  Timer? _timer;
  bool _disposed = false;

  int get queued => _pending == null ? 0 : 1;
  int _now() => _clock().inMilliseconds;

  /// Source milliseconds are used only for pacing, not for a fixed delay.
  void add(Uint8List bytes, [int? source]) {
    if (_disposed) return;
    final now = _now();
    final time = source ?? now;
    final previous = _lastSource;
    if (previous != null && time < previous - 1000) clear();
    final last = _lastShownAt;
    final lastSource = _lastSource;
    _pending = _Frame(bytes, time);
    if (last == null || lastSource == null) {
      _due = now;
    } else if (_due == null) {
      final spacing = (time - lastSource).clamp(0, maxPacingMs).toInt();
      _due = last + spacing;
    }
    // Replacing a waiting frame never pushes its scheduled time farther out.
    pump();
  }

  void pump() {
    _timer?.cancel();
    _timer = null;
    final next = _pending;
    if (_disposed || next == null) return;
    final now = _now();
    final due = _due ?? now;
    if (now < due) {
      _timer = _schedule(Duration(milliseconds: math.max(1, due - now)), pump);
      return;
    }
    _pending = null;
    _due = null;
    _lastShownAt = now;
    _lastSource = next.source;
    onFrame(next.bytes);
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _pending = null;
    _due = null;
    _lastShownAt = null;
    _lastSource = null;
  }

  void dispose() {
    _disposed = true;
    clear();
  }
}

class _Frame {
  const _Frame(this.bytes, this.source);
  final Uint8List bytes;
  final int source;
}
