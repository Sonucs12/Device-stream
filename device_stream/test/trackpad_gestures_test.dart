import 'dart:ui';

import 'package:device_stream/core/trackpad_gestures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int now;
  late List<String> log;
  late TrackpadGestures pad;

  setUp(() {
    now = 1000;
    log = [];
    pad = TrackpadGestures(
      nowMs: () => now,
      sensitivity: 1,
      onMove: (dx, dy) => log.add('move ${dx.round()},${dy.round()}'),
      onButton: (b, a) => log.add('$b$a'),
      onScroll: (n) => log.add('scroll ${n.toStringAsFixed(2)}'),
      onZoom: (n) => log.add('zoom ${n.toStringAsFixed(2)}'),
      onKey: (k) => log.add(k),
    );
  });

  void tap(int id, Offset at, {int ms = 80}) {
    pad.down(id, at);
    now += ms;
    pad.up(id);
  }

  test('a tap clicks and a slide moves without clicking', () {
    tap(1, const Offset(50, 50));
    expect(log, ['lc']);

    log.clear();
    now += 1000;
    pad.down(1, const Offset(50, 50));
    pad.move(1, const Offset(60, 50));
    pad.move(1, const Offset(70, 50));
    now += 100;
    pad.up(1);
    expect(log.every((e) => e.startsWith('move')), isTrue);
    expect(log, isNotEmpty);
  });

  test('a small wobble inside a tap does not move the pointer', () {
    pad.down(1, const Offset(50, 50));
    pad.move(1, const Offset(53, 51));
    now += 80;
    pad.up(1);
    expect(log, ['lc']);
  });

  test('two quick taps click twice for a double click', () {
    tap(1, const Offset(50, 50));
    now += 100;
    tap(1, const Offset(50, 50));
    expect(log, ['lc', 'lc']);
  });

  test('tap then drag holds the left button until the finger lifts', () {
    tap(1, const Offset(50, 50));
    log.clear();
    now += 100;
    pad.down(1, const Offset(50, 50));
    pad.move(1, const Offset(80, 50));
    pad.move(1, const Offset(110, 50));
    expect(log.first, 'ld');
    expect(pad.dragging, isTrue);
    pad.up(1);
    expect(log.last, 'lu');
    expect(pad.dragging, isFalse);
  });

  test('a slow second touch is not a drag', () {
    tap(1, const Offset(50, 50));
    log.clear();
    now += 800;
    pad.down(1, const Offset(50, 50));
    pad.move(1, const Offset(90, 50));
    pad.up(1);
    expect(log.contains('ld'), isFalse);
  });

  test('two fingers moving up scroll down, and a two-finger tap right-clicks', () {
    pad.down(1, const Offset(40, 200));
    pad.down(2, const Offset(120, 200));
    for (var i = 1; i <= 6; i++) {
      pad.move(1, Offset(40, 200 - i * 12.0));
      pad.move(2, Offset(120, 200 - i * 12.0));
    }
    pad.up(1);
    pad.up(2);
    final scrolls = log.where((e) => e.startsWith('scroll')).map((e) => double.parse(e.split(' ').last));
    expect(scrolls, isNotEmpty);
    expect(scrolls.every((n) => n > 0), isTrue);
    expect(log.contains('rc'), isFalse);

    log.clear();
    now += 1000;
    pad.down(1, const Offset(40, 200));
    pad.down(2, const Offset(120, 200));
    now += 90;
    pad.up(1);
    pad.up(2);
    expect(log, ['rc']);
  });

  test('pinching zooms and does not scroll', () {
    pad.down(1, const Offset(100, 200));
    pad.down(2, const Offset(160, 200));
    for (var i = 1; i <= 6; i++) {
      pad.move(1, Offset(100 - i * 10.0, 200));
      pad.move(2, Offset(160 + i * 10.0, 200));
    }
    expect(log.any((e) => e.startsWith('zoom')), isTrue);
    expect(log.any((e) => e.startsWith('scroll')), isFalse);
  });

  test('a three-finger swipe presses one shortcut once', () {
    pad.down(1, const Offset(60, 300));
    pad.down(2, const Offset(120, 300));
    pad.down(3, const Offset(180, 300));
    for (var i = 1; i <= 8; i++) {
      for (final id in [1, 2, 3]) {
        pad.move(id, Offset(60.0 + id * 60 - 60, 300 - i * 15.0));
      }
    }
    expect(log.where((e) => e == 'task-view'), hasLength(1));
    expect(log.any((e) => e.startsWith('move')), isFalse);
  });

  test('lifting one finger after two does not make the pointer jump', () {
    pad.down(1, const Offset(40, 200));
    pad.down(2, const Offset(120, 200));
    for (var i = 1; i <= 4; i++) {
      pad.move(1, Offset(40, 200 - i * 12.0));
      pad.move(2, Offset(120, 200 - i * 12.0));
    }
    pad.up(2);
    log.clear();
    pad.move(1, const Offset(40, 100));
    expect(log, isEmpty);
  });

  test('release lets go of a held button', () {
    tap(1, const Offset(50, 50));
    now += 100;
    pad.down(1, const Offset(50, 50));
    pad.move(1, const Offset(90, 50));
    log.clear();
    pad.release();
    expect(log, ['lu']);
  });
}
