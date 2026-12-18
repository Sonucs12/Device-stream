import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:device_stream/controllers/screen_share_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _Rig {
  _Rig({this.canShare = true, this.grant = true, this.tuned, this.playout = Duration.zero}) {
    controller = ScreenShareController(
      canShare: canShare,
      connected: () => connected,
      peerName: () => 'Other device',
      sendText: texts.add,
      sendBinary: frames.add,
      startCapture: () async { starts++; return grant; },
      stopCapture: () async { stops++; },
      playoutDelay: playout,
      tune: tuned?.add,
    );
  }

  final List<int>? tuned;
  final Duration playout;
  final bool canShare;
  final bool grant;
  bool connected = true;
  final texts = <String>[];
  final frames = <Uint8List>[];
  int starts = 0, stops = 0;
  late final ScreenShareController controller;

  List<String> get kinds => [for (final t in texts) (jsonDecode(t) as Map)['kind'] as String];

  void receive(String kind) => controller.handleText(jsonEncode({'kind': kind}));

  Future<void> startSharing() async {
    controller.offer();
    receive('screen-accept');
    await Future<void>.delayed(Duration.zero);
  }

  static Uint8List jpeg([int size = 16]) =>
      Uint8List.fromList([0xFF, 0xD8, 0xFF, ...List.filled(size, 1)]);
}

void main() {
  test('both capture-capable peers can reverse source after stopping', () async {
    final a = _Rig(), b = _Rig();
    a.controller.offer();
    b.receive(a.kinds.last);
    await b.controller.answer(true);
    a.receive(b.kinds.last);
    await Future<void>.delayed(Duration.zero);
    b.receive(a.kinds.last);
    expect(a.controller.state.value, ScreenShareState.sharing);
    expect(b.controller.state.value, ScreenShareState.viewing);
    await b.controller.stop();
    a.receive(b.kinds.last);
    expect(a.controller.state.value, ScreenShareState.idle);
    a.controller.requestView();
    expect(a.controller.viewingRemote, isTrue);
    b.receive(a.kinds.last);
    await b.controller.answer(true);
    a.receive(b.kinds.last);
    expect(b.controller.state.value, ScreenShareState.sharing);
    expect(a.controller.state.value, ScreenShareState.viewing);
    a.controller.dispose(); b.controller.dispose();
  });

  test('viewing can start while old capture stops, but a new capture must wait', () async {
    final release = Completer<void>();
    final sent = <String>[];
    var starts = 0;
    final c = ScreenShareController(canShare: true, connected: () => true,
      peerName: () => 'PC', sendText: sent.add, sendBinary: (_) => fail('late frame'),
      startCapture: () async { starts++; return true; },
      stopCapture: () => release.future);
    addTearDown(c.dispose);
    c.offer();
    c.handleText('{"kind":"screen-accept"}');
    await Future<void>.delayed(Duration.zero);
    expect(c.state.value, ScreenShareState.sharing);
    c.handleText('{"kind":"screen-stop"}');
    expect(c.state.value, ScreenShareState.idle);
    c.offer();
    expect(c.state.value, ScreenShareState.idle);
    c.handleText('{"kind":"screen-request"}');
    expect(c.prompt.value, isNull);
    expect(sent.last, '{"kind":"screen-decline"}');
    c.requestView();
    expect(c.viewingRemote, isTrue);
    expect(sent.last, '{"kind":"screen-request"}');
    c.handleText('{"kind":"screen-start"}');
    expect(c.state.value, ScreenShareState.viewing);
    c.onCapturedFrame(_Rig.jpeg());
    c.onCaptureStopped();
    expect(c.state.value, ScreenShareState.viewing);
    await c.stop();
    // An offer to show the other screen is also safe during local teardown.
    c.handleText('{"kind":"screen-offer"}');
    expect(c.prompt.value?.kind, ScreenPromptKind.offer);
    await c.answer(true);
    c.handleText('{"kind":"screen-start"}');
    expect(c.state.value, ScreenShareState.viewing);
    await c.stop();
    release.complete();
    await Future<void>.delayed(Duration.zero);
    c.offer();
    expect(c.state.value, ScreenShareState.waiting);
    expect(starts, 1);
  });

  test('a stop that never returns is released after the timeout', () async {
    final sent = <String>[];
    final c = ScreenShareController(canShare: true, connected: () => true,
      peerName: () => 'PC', sendText: sent.add, sendBinary: (_) {},
      startCapture: () async => true,
      stopCapture: () => Completer<void>().future,
      stopTimeout: const Duration(milliseconds: 30));
    addTearDown(c.dispose);
    c.offer();
    c.handleText('{"kind":"screen-accept"}');
    await Future<void>.delayed(Duration.zero);
    c.handleText('{"kind":"screen-stop"}');
    c.offer();
    expect(c.state.value, ScreenShareState.idle);
    expect(c.notice.value, 'Previous screen capture is stopping.');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    c.offer();
    expect(c.state.value, ScreenShareState.waiting);
  });

  test('a request is refused while the old capture stops, then prompts after release', () async {
    final release = Completer<void>();
    final sent = <String>[];
    final c = ScreenShareController(canShare: true, connected: () => true,
      peerName: () => 'PC', sendText: sent.add, sendBinary: (_) {},
      startCapture: () async => true, stopCapture: () => release.future);
    addTearDown(c.dispose);
    c.offer();
    c.handleText('{"kind":"screen-accept"}');
    await Future<void>.delayed(Duration.zero);
    c.handleText('{"kind":"screen-stop"}');
    c.handleText('{"kind":"screen-request"}');
    expect(c.prompt.value, isNull);
    expect(sent.last, '{"kind":"screen-decline"}');
    release.complete();
    await Future<void>.delayed(Duration.zero);
    c.handleText('{"kind":"screen-request"}');
    expect(c.prompt.value?.kind, ScreenPromptKind.request);
  });

  test('cancelled capture cannot leak frames or overlap a later capture', () async {
    final consent = Completer<bool>();
    final sent = <String>[];
    var stops = 0;
    final c = ScreenShareController(canShare: true, connected: () => true,
      peerName: () => 'PC', sendText: sent.add, sendBinary: (_) => fail('late frame'),
      startCapture: () => consent.future, stopCapture: () async { stops++; });
    c.offer();
    c.handleText('{"kind":"screen-accept"}');
    expect(c.state.value, ScreenShareState.starting);
    await c.stop();
    c.offer();
    expect(c.state.value, ScreenShareState.idle);
    consent.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(stops, greaterThanOrEqualTo(1));
    c.onCapturedFrame(_Rig.jpeg());
    expect(sent.any((s) => s.contains('screen-start')), isFalse);
    c.offer();
    expect(c.state.value, ScreenShareState.waiting);
    c.dispose();
  });

  test('pending incoming request cannot be overridden by a local offer', () {
    final rig = _Rig();
    rig.receive('screen-request');
    rig.controller.offer();
    rig.controller.requestView();
    expect(rig.texts, isEmpty);
    expect(rig.controller.prompt.value?.kind, ScreenPromptKind.request);
    rig.controller.dispose();
  });

  test('offering waits for the other device and sends one offer', () {
    final rig = _Rig();
    rig.controller.offer();
    rig.controller.offer();
    expect(rig.controller.state.value, ScreenShareState.waiting);
    expect(rig.kinds, ['screen-offer']);
    rig.controller.dispose();
  });

  test('a device that cannot capture never offers or accepts a request', () {
    final rig = _Rig(canShare: false);
    rig.controller.offer();
    expect(rig.controller.state.value, ScreenShareState.idle);
    rig.receive('screen-request');
    expect(rig.controller.prompt.value, isNull);
    expect(rig.kinds, ['screen-decline']);
    rig.controller.dispose();
  });

  test('nothing is sent when not connected', () {
    final rig = _Rig()..connected = false;
    rig.controller.offer();
    rig.controller.requestView();
    expect(rig.controller.state.value, ScreenShareState.idle);
    expect(rig.texts, isEmpty);
    rig.controller.dispose();
  });

  test('accepted offer starts capture after Android allows it', () async {
    final rig = _Rig();
    await rig.startSharing();
    expect(rig.starts, 1);
    expect(rig.controller.state.value, ScreenShareState.sharing);
    expect(rig.kinds, ['screen-offer', 'screen-start']);
    rig.controller.dispose();
  });

  test('declining the Android capture prompt ends the share', () async {
    final rig = _Rig(grant: false);
    await rig.startSharing();
    expect(rig.controller.state.value, ScreenShareState.idle);
    expect(rig.kinds, ['screen-offer', 'screen-decline']);
    expect(rig.controller.notice.value, isNotNull);
    rig.controller.dispose();
  });

  test('a peer decline returns to idle', () {
    final rig = _Rig();
    rig.controller.offer();
    rig.receive('screen-decline');
    expect(rig.controller.state.value, ScreenShareState.idle);
    rig.controller.dispose();
  });

  test('an accept nobody asked for does not start capture', () async {
    final rig = _Rig();
    rig.receive('screen-accept');
    await Future<void>.delayed(Duration.zero);
    expect(rig.starts, 0);
    expect(rig.controller.state.value, ScreenShareState.idle);
    rig.controller.dispose();
  });

  test('a request prompts, and only Allow starts capture', () async {
    final rig = _Rig();
    rig.receive('screen-request');
    expect(rig.controller.prompt.value?.kind, ScreenPromptKind.request);
    expect(rig.starts, 0);
    await rig.controller.answer(true);
    expect(rig.starts, 1);
    expect(rig.controller.state.value, ScreenShareState.sharing);
    expect(rig.controller.prompt.value, isNull);
    rig.controller.dispose();
  });

  test('declining a request sends decline and captures nothing', () async {
    final rig = _Rig();
    rig.receive('screen-request');
    await rig.controller.answer(false);
    expect(rig.starts, 0);
    expect(rig.kinds, ['screen-decline']);
    expect(rig.controller.state.value, ScreenShareState.idle);
    rig.controller.dispose();
  });

  test('a second request while busy is refused without a prompt', () {
    final rig = _Rig();
    rig.receive('screen-request');
    rig.receive('screen-offer');
    expect(rig.kinds, ['screen-decline']);
    expect(rig.controller.prompt.value?.kind, ScreenPromptKind.request);
    rig.controller.dispose();
  });

  test('viewing begins only after we allowed or asked for it', () {
    final rig = _Rig(canShare: false);
    rig.receive('screen-start');
    expect(rig.controller.state.value, ScreenShareState.idle);

    rig.controller.requestView();
    rig.receive('screen-start');
    expect(rig.controller.state.value, ScreenShareState.viewing);
    rig.controller.dispose();
  });

  test('accepting an offer then viewing sends accept and acknowledges frames', () async {
    final rig = _Rig(canShare: false);
    rig.receive('screen-offer');
    await rig.controller.answer(true);
    rig.receive('screen-start');
    expect(rig.controller.state.value, ScreenShareState.viewing);
    rig.controller.ack();
    expect(rig.kinds, ['screen-accept', 'screen-ack']);
    rig.controller.dispose();
  });

  test('frames are ignored unless viewing and must be small JPEGs', () {
    final rig = _Rig(canShare: false);
    rig.controller.handleBinary(_Rig.jpeg());
    expect(rig.controller.frame.value, isNull);

    rig.controller.requestView();
    rig.receive('screen-start');
    rig.controller.handleBinary([1, 2, 3, 4, 5]);
    expect(rig.controller.frame.value, isNull);
    rig.controller.handleBinary(List.filled(ScreenShareController.maxFrame + 1, 0xFF));
    expect(rig.controller.frame.value, isNull);
    rig.controller.handleBinary(_Rig.jpeg());
    expect(rig.controller.frame.value, isNotNull);
    rig.controller.dispose();
  });

  test('a slow viewer limits frames in flight and an ack frees one', () async {
    final rig = _Rig();
    await rig.startSharing();
    for (var i = 0; i < 5; i++) {
      rig.controller.onCapturedFrame(_Rig.jpeg());
    }
    expect(rig.frames.length, 4);
    rig.receive('screen-ack');
    rig.controller.onCapturedFrame(_Rig.jpeg());
    expect(rig.frames.length, 5);
    rig.controller.dispose();
  });

  test('captured frames are not sent unless sharing', () {
    final rig = _Rig();
    rig.controller.onCapturedFrame(_Rig.jpeg());
    expect(rig.frames, isEmpty);
    rig.controller.dispose();
  });

  test('stop from the viewer ends sharing and stops capture', () async {
    final rig = _Rig();
    await rig.startSharing();
    rig.receive('screen-stop');
    await Future<void>.delayed(Duration.zero);
    expect(rig.controller.state.value, ScreenShareState.idle);
    expect(rig.stops, 1);
    rig.controller.dispose();
  });

  test('stopping locally tells the peer and stops capture', () async {
    final rig = _Rig();
    await rig.startSharing();
    await rig.controller.stop();
    expect(rig.kinds.last, 'screen-stop');
    expect(rig.stops, 1);
    expect(rig.controller.state.value, ScreenShareState.idle);
    rig.controller.dispose();
  });

  test('reset on disconnect stops capture and clears the frame', () async {
    final rig = _Rig();
    await rig.startSharing();
    rig.controller.reset();
    expect(rig.controller.state.value, ScreenShareState.idle);
    expect(rig.stops, 1);

    final viewer = _Rig(canShare: false);
    viewer.controller.requestView();
    viewer.receive('screen-start');
    viewer.controller.handleBinary(_Rig.jpeg());
    viewer.controller.reset();
    expect(viewer.controller.frame.value, isNull);
    expect(viewer.controller.notice.value, isNotNull);
    rig.controller.dispose();
    viewer.controller.dispose();
  });

  test('malformed or foreign messages are ignored', () {
    final rig = _Rig();
    expect(rig.controller.handleText('{"kind":"sync-state"}'), isFalse);
    expect(rig.controller.handleText('{"kind":"screen-' + 'x' * 200), isFalse);
    expect(rig.controller.handleText('{"kind":"screen-bogus"'), isFalse);
    expect(rig.controller.state.value, ScreenShareState.idle);
    rig.controller.dispose();
  });

  test('frames carry the source time and play back through the buffer', () async {
    final source = _Rig();
    await source.startSharing();
    final jpeg = _Rig.jpeg(32);
    source.controller.onCapturedFrame(jpeg);
    final sent = source.frames.single;
    expect(sent.length, jpeg.length + 6);
    expect(sent.sublist(0, 2), [0x44, 0x53]);

    final viewer = _Rig(canShare: false);
    viewer.controller.requestView();
    viewer.receive('screen-start');
    viewer.controller.handleBinary(sent);
    expect(viewer.controller.frame.value, jpeg);
    expect(viewer.kinds.last, 'screen-ack');
    source.controller.dispose();
    viewer.controller.dispose();
  });

  test('a short buffer holds the first frame back and smooth mode lengthens it', () async {
    final viewer = _Rig(canShare: false, playout: const Duration(milliseconds: 60));
    viewer.controller.requestView();
    viewer.receive('screen-start');
    viewer.controller.handleBinary(_Rig.jpeg());
    expect(viewer.controller.frame.value, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(viewer.controller.frame.value, isNotNull);

    viewer.controller.setSmooth(true);
    expect(viewer.controller.smooth.value, isTrue);
    viewer.controller.setSmooth(false);
    expect(viewer.controller.smooth.value, isFalse);
    viewer.controller.dispose();
  });

  test('a slow acknowledgement lowers the effort of the source', () async {
    final tuned = <int>[];
    final rig = _Rig(tuned: tuned);
    await rig.startSharing();
    expect(tuned, [1]);
    rig.controller.onCapturedFrame(_Rig.jpeg());
    await Future<void>.delayed(const Duration(milliseconds: 260));
    rig.receive('screen-ack');
    expect(tuned, [1, 2]);
    rig.controller.dispose();
  });

  test('many quick acknowledgements raise the effort again', () async {
    final tuned = <int>[];
    final rig = _Rig(tuned: tuned);
    await rig.startSharing();
    for (var i = 0; i < 25; i++) {
      rig.controller.onCapturedFrame(_Rig.jpeg());
      rig.receive('screen-ack');
    }
    expect(tuned, [1, 0]);
    rig.controller.dispose();
  });

  test('older frames without a header still play', () {
    final viewer = _Rig(canShare: false);
    viewer.controller.requestView();
    viewer.receive('screen-start');
    final raw = _Rig.jpeg(8);
    viewer.controller.handleBinary(raw);
    expect(viewer.controller.frame.value, raw);
    viewer.controller.dispose();
  });
}
