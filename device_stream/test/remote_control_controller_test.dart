import 'dart:async';
import 'dart:convert';

import 'package:device_stream/controllers/remote_control_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _Input implements RemoteInput {
  _Input(this.rig);
  final _Rig rig;
  @override
  Future<String?> prepare() async => rig.problem;
  @override
  void pointer(ControlAction action, double x, double y) => rig.injected.add((action, x, y));
  @override
  void key(String name) => rig.keys.add(name);
  @override
  void text(String text) => rig.typed.add(text);
  @override
  void scroll(double x, double y, double notches) => rig.scrolled.add((x, y, notches));
  @override
  void release() => rig.released++;
}

class _Rig {
  _Rig({this.canBeControlled = true, this.problem}) {
    control = RemoteControlController(
      input: canBeControlled ? _Input(this) : null,
      connected: () => connected,
      viewing: () => viewing,
      sharing: () => sharing,
      screenState: screen,
      peerName: () => 'Other device',
      sendText: texts.add,
    );
  }

  final bool canBeControlled;
  final String? problem;
  final screen = ValueNotifier<int>(0);
  bool connected = true, viewing = false, sharing = false;
  final texts = <String>[];
  final injected = <(ControlAction, double, double)>[];
  final keys = <String>[];
  final typed = <String>[];
  final scrolled = <(double, double, double)>[];
  int released = 0;
  late final RemoteControlController control;

  List<String> get kinds => [for (final t in texts) (jsonDecode(t) as Map)['kind'] as String];
  void receive(String kind, [Map<String, dynamic> fields = const {}]) =>
      control.handleText(jsonEncode({'kind': kind, ...fields}));
  void screenChanged() => screen.value++;
}

void main() {
  test('control needs the other device to allow it and then moves input', () async {
    final viewer = _Rig()..viewing = true, source = _Rig()..sharing = true;
    addTearDown(viewer.control.dispose);
    addTearDown(source.control.dispose);

    viewer.control.request();
    expect(viewer.control.state.value, RemoteControlState.requesting);
    expect(viewer.kinds, ['control-request']);

    source.control.handleText(viewer.texts.single);
    expect(source.control.prompt.value, 'Other device');
    expect(source.control.state.value, RemoteControlState.off);
    await source.control.answer(true);
    expect(source.control.state.value, RemoteControlState.controlled);

    viewer.control.handleText(source.texts.single);
    expect(viewer.control.state.value, RemoteControlState.controlling);

    viewer.control.send(ControlAction.down, .25, .5);
    viewer.control.send(ControlAction.up, 1.5, -1);
    for (final text in viewer.texts.skip(1)) { source.control.handleText(text); }
    expect(source.injected, [(ControlAction.down, .25, .5), (ControlAction.up, 1.0, 0.0)]);
  });

  test('keys, typing and scrolling reach the controlled device only after it allowed control', () async {
    final viewer = _Rig()..viewing = true, source = _Rig()..sharing = true;
    addTearDown(viewer.control.dispose);
    addTearDown(source.control.dispose);
    viewer.control.sendKey('enter');
    expect(viewer.texts, isEmpty);

    viewer.control.request();
    source.control.handleText(viewer.texts.single);
    // Not allowed yet: everything is dropped.
    source.receive('control-key', {'k': 'nav-home'});
    source.receive('control-text', {'t': 'hi'});
    expect(source.keys, isEmpty);
    expect(source.typed, isEmpty);

    await source.control.answer(true);
    viewer.control.handleText(source.texts.single);
    viewer.texts.clear();
    viewer.control.sendKey('nav-home');
    viewer.control.sendKey('not-a-key');
    viewer.control.sendText('a' * 250);
    viewer.control.sendScroll(.5, .5, 3);
    for (final text in viewer.texts) { source.control.handleText(text); }
    expect(source.keys, ['nav-home']);
    expect(source.typed.map((t) => t.length), [100, 100, 50]);
    expect(source.scrolled, [(.5, .5, 3.0)]);

    // Keys outside the list never run, even if a peer sends them.
    source.receive('control-key', {'k': 'rm -rf'});
    expect(source.keys, ['nav-home']);
  });

  test('input is ignored until the user has allowed control', () {
    final source = _Rig()..sharing = true;
    addTearDown(source.control.dispose);
    source.receive('control-input', {'a': 'd', 'x': .5, 'y': .5});
    expect(source.injected, isEmpty);
    source.receive('control-request');
    source.receive('control-input', {'a': 'd', 'x': .5, 'y': .5});
    expect(source.injected, isEmpty);
  });

  test('declining, an unsupported device and a missing share all refuse', () async {
    final source = _Rig()..sharing = true;
    addTearDown(source.control.dispose);
    source.receive('control-request');
    await source.control.answer(false);
    expect(source.kinds, ['control-decline']);
    expect(source.control.state.value, RemoteControlState.off);

    final idle = _Rig();
    addTearDown(idle.control.dispose);
    idle.receive('control-request');
    expect(idle.kinds, ['control-decline']);
    expect(idle.control.prompt.value, isNull);

    final unsupported = _Rig(canBeControlled: false)..sharing = true;
    addTearDown(unsupported.control.dispose);
    unsupported.receive('control-request');
    expect(unsupported.kinds, ['control-decline']);
  });

  test('a device that is not set up tells the user and declines', () async {
    final source = _Rig(problem: 'Turn on accessibility.')..sharing = true;
    addTearDown(source.control.dispose);
    source.receive('control-request');
    await source.control.answer(true);
    expect(source.kinds, ['control-decline']);
    expect(source.control.state.value, RemoteControlState.off);
    expect(source.control.notice.value, 'Turn on accessibility.');
  });

  test('the viewer is told when control is declined', () {
    final viewer = _Rig()..viewing = true;
    addTearDown(viewer.control.dispose);
    viewer.control.request();
    viewer.receive('control-decline');
    expect(viewer.control.state.value, RemoteControlState.off);
    expect(viewer.control.notice.value, isNotNull);
  });

  test('either side can stop and the controlled side releases the mouse', () async {
    final source = _Rig()..sharing = true;
    addTearDown(source.control.dispose);
    source.receive('control-request');
    await source.control.answer(true);
    source.control.stop();
    expect(source.released, 1);
    expect(source.kinds.last, 'control-stop');
    expect(source.control.state.value, RemoteControlState.off);

    source.receive('control-request');
    await source.control.answer(true);
    source.receive('control-stop');
    expect(source.released, 2);
    expect(source.control.state.value, RemoteControlState.off);
  });

  test('control ends when the screen share ends or the link drops', () async {
    final source = _Rig()..sharing = true;
    addTearDown(source.control.dispose);
    source.receive('control-request');
    await source.control.answer(true);
    source.sharing = false;
    source.screenChanged();
    expect(source.control.state.value, RemoteControlState.off);
    expect(source.released, 1);

    final viewer = _Rig()..viewing = true;
    addTearDown(viewer.control.dispose);
    viewer.control.request();
    viewer.receive('control-accept');
    expect(viewer.control.state.value, RemoteControlState.controlling);
    viewer.viewing = false;
    viewer.screenChanged();
    expect(viewer.control.state.value, RemoteControlState.off);
  });

  test('malformed input is dropped', () async {
    final source = _Rig()..sharing = true;
    addTearDown(source.control.dispose);
    source.receive('control-request');
    await source.control.answer(true);
    source.receive('control-input', {'a': 'z', 'x': .5, 'y': .5});
    source.receive('control-input', {'a': 'd', 'x': 'left', 'y': .5});
    source.receive('control-input', {'a': 'd', 'x': .5});
    expect(source.control.handleText('{"kind":"control-input","a":"d","x":${'9' * 200}}'), isFalse);
    expect(source.injected, isEmpty);
  });
}
