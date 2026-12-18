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

  FramePlayout make([int delay = 400]) => FramePlayout(
    delay: Duration(milliseconds: delay),
    onFrame: (bytes) => shown.add(bytes.first),
    clock: () => Duration(milliseconds: clock.now),
    schedule: clock.schedule,
  );

  setUp(() {
    clock = _Clock();
    shown = [];
    playout = make();
  });
  tearDown(() => playout.dispose());

  test('the first frame waits for the delay', () {
    playout.add(_frame(1), 0);
    expect(shown, isEmpty);
    expect(clock.waits.last, const Duration(milliseconds: 400));
    clock.now = 400;
    playout.pump();
    expect(shown, [1]);
  });

  test('frames keep the spacing they had on the source', () {
    playout.add(_frame(1), 0);
    playout.add(_frame(2), 100);
    playout.add(_frame(3), 200);
    clock.now = 400;
    playout.pump();
    expect(shown, [1]);
    expect(clock.waits.last, const Duration(milliseconds: 100));
    clock.now = 500;
    playout.pump();
    expect(shown, [1, 2]);
    clock.now = 600;
    playout.pump();
    expect(shown, [1, 2, 3]);
  });

  test('a burst that arrives together still plays evenly', () {
    for (var i = 0; i < 4; i++) {
      clock.now = 50; // all four arrive at the same moment
      playout.add(_frame(i), i * 100);
    }
    clock.now = 450;
    playout.pump();
    expect(shown, [0]);
    clock.now = 650;
    playout.pump();
    // Frames 1 and 2 are both due; only the newest is drawn.
    expect(shown, [0, 2]);
  });

  test('when several frames are due only the newest is drawn', () {
    playout.add(_frame(1), 0);
    playout.add(_frame(2), 50);
    clock.now = 1000;
    playout.pump();
    expect(shown, [2]);
  });

  test('a frame that arrives late is not shown early and delays the rest', () {
    playout.add(_frame(1), 0);
    clock.now = 400;
    playout.pump();
    clock.now = 900;
    playout.add(_frame(2), 100); // due at 500, arrives at 900
    expect(shown, [1, 2]);
    playout.add(_frame(3), 200); // keeps its 100 ms spacing after frame 2
    expect(clock.waits.last, const Duration(milliseconds: 100));
  });

  test('zero delay shows a frame at once', () {
    playout.dispose();
    playout = make(0);
    playout.add(_frame(7), 0);
    expect(shown, [7]);
  });

  test('changing the delay moves waiting frames without a jump', () {
    playout.add(_frame(1), 0);
    playout.setDelay(const Duration(seconds: 2));
    clock.now = 400;
    playout.pump();
    expect(shown, isEmpty);
    clock.now = 2000;
    playout.pump();
    expect(shown, [1]);
  });

  test('a restarted source clock anchors again', () {
    playout.add(_frame(1), 50000);
    clock.now = 400;
    playout.pump();
    playout.add(_frame(2), 10); // the sender began a new session
    clock.now = 800;
    playout.pump();
    expect(shown, [1, 2]);
  });

  test('adaptive buffering drains due frames while keeping the queue bounded', () {
    for (var i = 0; i < FramePlayout.maxQueued + 20; i++) {
      playout.add(_frame(i % 200), i * 10);
      expect(playout.queued, lessThanOrEqualTo(FramePlayout.maxQueued));
    }
    expect(shown, isNotEmpty);
    expect(playout.queued, greaterThan(0));
    clock.now = 5000;
    playout.pump();
    expect(shown.last, FramePlayout.maxQueued + 19);
    expect(playout.queued, 0);
  });

  test('clear drops waiting frames and the queue stays bounded', () {
    // Equal source timestamps hold every frame until the first due time,
    // exercising the hard capacity rather than adaptive latency adjustment.
    for (var i = 0; i < FramePlayout.maxQueued + 20; i++) {
      playout.add(_frame(i % 200), 0);
      expect(playout.queued, lessThanOrEqualTo(FramePlayout.maxQueued));
    }
    expect(playout.queued, FramePlayout.maxQueued);
    playout.clear();
    expect(playout.queued, 0);
    clock.now = 5000;
    playout.pump();
    expect(shown, isEmpty);
  });
}
