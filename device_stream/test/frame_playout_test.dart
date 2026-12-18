import 'dart:async';
import 'dart:typed_data';

import 'package:device_stream/core/frame_playout.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  int now = 0;
  final waits = <Duration>[];
  Timer schedule(Duration wait, void Function() run) {
    waits.add(wait);
    return Timer(const Duration(days: 1), run);
  }
}

Uint8List _frame(int id) => Uint8List.fromList([id]);

void main() {
  late _Clock clock;
  late List<int> shown;
  late FramePlayout playout;

  setUp(() {
    clock = _Clock();
    shown = [];
    playout = FramePlayout(
      onFrame: (bytes) => shown.add(bytes.first),
      clock: () => Duration(milliseconds: clock.now),
      schedule: clock.schedule,
    );
  });
  tearDown(() => playout.dispose());

  test('first frame and regularly spaced frames show immediately', () {
    playout.add(_frame(1), 0);
    expect(shown, [1]);
    clock.now = 50;
    playout.add(_frame(2), 50);
    expect(shown, [1, 2]);
    expect(playout.queued, 0);
  });

  test('burst retains only newest frame without extending its presentation time', () {
    playout.add(_frame(1), 0);
    clock.now = 5;
    playout.add(_frame(2), 33);
    expect(clock.waits.last.inMilliseconds, 28);
    clock.now = 10;
    playout.add(_frame(3), 66);
    expect(clock.waits.last.inMilliseconds, 23);
    expect(playout.queued, 1);
    clock.now = 33;
    playout.pump();
    expect(shown, [1, 3]);
    expect(playout.queued, 0);
  });

  test('slow source or late arrival is not deliberately delayed', () {
    playout.add(_frame(1), 0);
    clock.now = 800;
    playout.add(_frame(2), 100);
    expect(shown, [1, 2]);
    expect(playout.queued, 0);
  });

  test('pacing waits at most one short frame interval', () {
    playout.add(_frame(1), 0);
    playout.add(_frame(2), 2000);
    expect(clock.waits.last.inMilliseconds, FramePlayout.maxPacingMs);
    clock.now = FramePlayout.maxPacingMs;
    playout.pump();
    expect(shown, [1, 2]);
  });

  test('restarted source clock shows new frame immediately', () {
    playout.add(_frame(1), 50000);
    playout.add(_frame(2), 50050);
    expect(playout.queued, 1);
    playout.add(_frame(3), 10);
    expect(shown, [1, 3]);
    expect(playout.queued, 0);
  });

  test('burst is bounded and the final frame is not lost', () {
    playout.add(_frame(0), 0);
    for (var i = 1; i < 110; i++) {
      playout.add(_frame(i), i * 10);
      expect(playout.queued, lessThanOrEqualTo(FramePlayout.maxQueued));
    }
    clock.now = 100;
    playout.pump();
    expect(shown, [0, 109]);
    expect(playout.queued, 0);
  });

  test('clear and dispose cancel pending frames', () {
    playout.add(_frame(1), 0);
    playout.add(_frame(2), 50);
    expect(playout.queued, 1);
    playout.clear();
    clock.now = 5000;
    playout.pump();
    expect(shown, [1]);
    playout.add(_frame(3), 60);
    playout.add(_frame(4), 90);
    playout.dispose();
    playout.pump();
    expect(shown, [1, 3]);
    expect(playout.queued, 0);
  });
}
