import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

/// Plays received frames at the spacing they had on the source, a little
/// later than they arrived. The delay absorbs network jitter so motion looks
/// even, like a video, instead of arriving in bursts.
class FramePlayout {
  FramePlayout({
    required this.onFrame,
    Duration delay = const Duration(milliseconds: 400),
    Duration Function()? clock,
    Timer Function(Duration wait, void Function() run)? schedule,
  })  : _delay = delay.inMilliseconds,
        _schedule = schedule ?? Timer.new {
    final watch = Stopwatch()..start();
    _clock = clock ?? (() => watch.elapsed);
  }

  final void Function(Uint8List frame) onFrame;
  final Timer Function(Duration wait, void Function() run) _schedule;
  late final Duration Function() _clock;

  static const maxQueued = 90;

  final _queue = Queue<_Frame>();
  int _delay;
  int? _sourceBase;
  int _localBase = 0;
  int _lastSource = 0;
  Timer? _timer;
  bool _disposed = false;

  int get queued => _queue.length;
  Duration get delay => Duration(milliseconds: _delay);

  int _now() => _clock().inMilliseconds;
  int _due(_Frame frame) => _localBase + frame.source - _sourceBase!;

  /// [source] is the frame time on the sending device, in milliseconds.
  /// Without it the arrival time is used.
  void add(Uint8List bytes, [int? source]) {
    if (_disposed) return;
    final now = _now();
    final time = source ?? now;
    final base = _sourceBase;
    if (base == null || time < _lastSource - 1000) {
      // First frame, or the source clock restarted: anchor the buffer.
      _queue.clear();
      _sourceBase = time;
      _localBase = now + _delay;
    } else {
      final early = _localBase + time - base - now;
      if (early < 0) {
        // Arrived after its turn: wait longer rather than play it late.
        _localBase -= early;
      } else if (early > _delay + 300) {
        // The buffer grew beyond what is needed: let the delay shrink back.
        _localBase -= early - _delay;
      }
    }
    _lastSource = time;
    _queue.add(_Frame(bytes, time));
    while (_queue.length > maxQueued) { _queue.removeFirst(); }
    pump();
  }

  /// Shows every frame that is due, newest only, then waits for the next.
  void pump() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || _queue.isEmpty) return;
    final now = _now();
    Uint8List? latest;
    while (_queue.isNotEmpty && _due(_queue.first) <= now) {
      latest = _queue.removeFirst().bytes;
    }
    if (latest != null) onFrame(latest);
    if (_queue.isNotEmpty) {
      final wait = math.max(1, _due(_queue.first) - now);
      _timer = _schedule(Duration(milliseconds: wait), pump);
    }
  }

  /// Changes the buffer without a jump in the frames already waiting.
  void setDelay(Duration value) {
    final next = value.inMilliseconds;
    if (next == _delay) return;
    if (_sourceBase != null) _localBase += next - _delay;
    _delay = next;
    pump();
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _queue.clear();
    _sourceBase = null;
    _lastSource = 0;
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
