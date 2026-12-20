import 'dart:math' as math;
import 'dart:ui';

enum _Mode { idle, move, drag, two, three, ignored }

class _Finger {
  _Finger(this.start, this.downAt) : last = start;
  final Offset start;
  Offset last;
  final int downAt;
}

/// Turns touches into laptop trackpad actions:
/// one finger moves, a tap clicks, tap then drag holds the button down,
/// two fingers scroll or pinch, a two-finger tap right-clicks and a
/// three-finger swipe switches windows.
class TrackpadGestures {
  TrackpadGestures({
    required this.onMove,
    required this.onButton,
    required this.onScroll,
    required this.onZoom,
    required this.onKey,
    int Function()? nowMs,
    this.sensitivity = 1.3,
  }) : _now = nowMs ?? (() => _clock.elapsedMilliseconds);

  static final _clock = Stopwatch()..start();

  final void Function(double dx, double dy) onMove;

  /// Button 'l' or 'r'; action 'd' (press), 'u' (release) or 'c' (click).
  final void Function(String button, String action) onButton;
  final void Function(double notches) onScroll;
  final void Function(double notches) onZoom;
  final void Function(String key) onKey;
  final int Function() _now;
  final double sensitivity;

  static const _slop = 8.0, _tapMs = 250, _doubleMs = 300, _swipe = 50.0;
  static const _scrollPx = 28.0, _zoomPx = 50.0;

  final _fingers = <int, _Finger>{};
  _Mode _mode = _Mode.idle;
  bool _moved = false, _dragArmed = false, _swiped = false;
  int _lastTapAt = 0, _twoDownAt = 0;
  Offset _centroid = Offset.zero, _centroidStart = Offset.zero;
  double _dist = 0, _pinchSum = 0, _scrollSum = 0, _twoTravel = 0;
  _TwoKind _two = _TwoKind.undecided;

  bool get dragging => _mode == _Mode.drag;

  Offset _mean(Iterable<_Finger> fingers) {
    var sum = Offset.zero;
    for (final f in fingers) { sum += f.last; }
    return sum / fingers.length.toDouble();
  }

  void down(int id, Offset position) {
    final now = _now();
    _fingers[id] = _Finger(position, now);
    if (_fingers.length == 1) {
      _mode = _Mode.move;
      _moved = false;
      _swiped = false;
      _dragArmed = _lastTapAt > 0 && now - _lastTapAt < _doubleMs;
      return;
    }
    if (_mode == _Mode.drag) onButton('l', 'u');
    _dragArmed = false;
    if (_fingers.length == 2 && (_mode == _Mode.move || _mode == _Mode.idle)) {
      _mode = _Mode.two;
      _moved = false;
      _two = _TwoKind.undecided;
      _twoDownAt = now;
      _twoTravel = _pinchSum = _scrollSum = 0;
      final two = _fingers.values.take(2).toList();
      _centroid = _mean(two);
      _dist = (two[0].last - two[1].last).distance;
    } else if (_fingers.length == 3 && (_mode == _Mode.two || _mode == _Mode.move)) {
      _mode = _Mode.three;
      _swiped = false;
      _centroidStart = _mean(_fingers.values);
    } else {
      _mode = _Mode.ignored;
    }
  }

  void move(int id, Offset position) {
    final f = _fingers[id];
    if (f == null) return;
    final delta = position - f.last;
    f.last = position;
    switch (_mode) {
      case _Mode.move:
      case _Mode.drag:
        if (!_moved) {
          if ((position - f.start).distance < _slop) return;
          _moved = true;
          if (_dragArmed && _mode == _Mode.move) {
            _mode = _Mode.drag;
            onButton('l', 'd');
          }
        }
        // Slow movement is precise; quick movement covers the screen.
        final gain = sensitivity * (1 + math.min(delta.distance, 24) / 12);
        onMove(delta.dx * gain, delta.dy * gain);
      case _Mode.two:
        final two = _fingers.values.take(2).toList();
        final centroid = _mean(two), dist = (two[0].last - two[1].last).distance;
        final dc = centroid - _centroid, dd = dist - _dist;
        _centroid = centroid;
        _dist = dist;
        _twoTravel += dc.distance + dd.abs();
        if (_twoTravel > _slop) _moved = true;
        if (_two == _TwoKind.undecided) {
          _pinchSum += dd.abs();
          _scrollSum += dc.dy.abs();
          if (_pinchSum > 14 && _pinchSum > _scrollSum) {
            _two = _TwoKind.pinch;
          } else if (_scrollSum > 10) {
            _two = _TwoKind.scroll;
          }
          return;
        }
        if (_two == _TwoKind.scroll) {
          // Fingers moving up show content further down.
          onScroll(-dc.dy / _scrollPx);
        } else {
          onZoom(dd / _zoomPx);
        }
      case _Mode.three:
        if (_swiped) return;
        final total = _mean(_fingers.values) - _centroidStart;
        if (total.distance < _swipe) return;
        _swiped = true;
        if (total.dy.abs() > total.dx.abs()) {
          onKey(total.dy < 0 ? 'task-view' : 'show-desktop');
        } else {
          onKey(total.dx > 0 ? 'alt-tab' : 'alt-shift-tab');
        }
      case _Mode.idle:
      case _Mode.ignored:
        break;
    }
  }

  void up(int id) {
    final f = _fingers.remove(id);
    if (f == null) return;
    final now = _now();
    switch (_mode) {
      case _Mode.move:
        if (!_moved && now - f.downAt < _tapMs) {
          onButton('l', 'c');
          // A second quick tap completes a double click; never chain a third.
          _lastTapAt = _dragArmed ? 0 : now;
        }
      case _Mode.drag:
        onButton('l', 'u');
        _lastTapAt = 0;
      case _Mode.two:
        if (!_moved && now - _twoDownAt < _tapMs) onButton('r', 'c');
        _mode = _Mode.ignored;
      case _Mode.three:
        _mode = _Mode.ignored;
      case _Mode.idle:
      case _Mode.ignored:
        break;
    }
    if (_fingers.isEmpty) _mode = _Mode.idle;
  }

  /// A cancelled touch ends a drag without clicking.
  void cancel(int id) {
    if (!_fingers.containsKey(id)) return;
    _moved = true;
    up(id);
  }

  /// Release anything held, for example when the page closes.
  void release() {
    if (_mode == _Mode.drag) onButton('l', 'u');
    _fingers.clear();
    _mode = _Mode.idle;
  }
}

enum _TwoKind { undecided, scroll, pinch }
