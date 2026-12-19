import 'dart:async';
import 'dart:io';

import 'package:device_stream/controllers/ecosystem_controller.dart';
import 'package:device_stream/controllers/remote_control_controller.dart';
import 'package:device_stream/controllers/screen_share_controller.dart';
import 'package:device_stream/ui/screens/screen_viewer_screen.dart';
import 'package:device_stream/ui/widgets/screen_frame_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A duplex socket pair tests the controller's teardown independently of
/// platform Wi-Fi hardware. Native ping timing itself is supplied by dart:io.
class _Socket implements WebSocket {
  final _messages = StreamController<dynamic>();
  late _Socket peer;
  bool closed = false;
  @override
  Duration? pingInterval;
  @override
  int? closeCode;
  @override
  String? closeReason;

  @override
  void add(dynamic data) {
    if (!closed && !peer.closed) peer._messages.add(data);
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    if (closed) return;
    closed = true;
    closeCode = code;
    closeReason = reason;
    unawaited(_messages.close());
    if (!peer.closed) {
      peer.closed = true;
      peer.closeCode = code;
      peer.closeReason = reason;
      unawaited(peer._messages.close());
    }
  }

  @override
  StreamSubscription<dynamic> listen(void Function(dynamic)? onData,
    {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      _messages.stream.listen(onData, onError: onError,
        onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('local network loss resets both peer sessions even while sync is paused', (tester) async {
    var available = true;
    final a = EcosystemController(() => 'Phone', linkAddresses: () async =>
      available ? ['192.168.1.2'] : []);
    final b = EcosystemController(() => 'PC', linkAddresses: () async => ['192.168.1.3']);
    await a.setAutoReconnect(false);
    await b.setAutoReconnect(false);
    a.enabled = true;
    b.enabled = true;
    a.peer = 'PC';
    b.peer = 'Phone';
    final one = _Socket(), two = _Socket();
    one.peer = two;
    two.peer = one;
    a.attachTestSocket(one);
    b.attachTestSocket(two);
    await tester.pump();
    expect(a.connected && b.connected, isTrue);
    expect(one.pingInterval, const Duration(seconds: 3));
    a.toggleSync();
    await tester.pump();
    expect(a.syncPaused && b.syncPaused, isTrue);
    available = false;
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(a.connected || b.connected, isFalse);
    expect(one.closed && two.closed, isTrue);
    expect(a.peer, isNull);
    expect(b.peer, isNull);
    expect(a.syncPaused || b.syncPaused, isFalse);
    expect(a.status, 'Connection lost');
    expect(b.status, 'Connection lost');
    a.dispose();
    b.dispose();
    await tester.pump();
  });

  testWidgets('tap hides and restores viewer controls without changing video layout', (tester) async {
    final controller = ScreenShareController(canShare: true,
      connected: () => true, peerName: () => 'PC', sendText: (_) {},
      sendBinary: (_) {}, startCapture: () async => true, stopCapture: () async {});
    controller.state.value = ScreenShareState.viewing;
    final control = RemoteControlController(canBeControlled: false, connected: () => true,
      viewing: () => true, sharing: () => false, screenState: controller.state, peerName: () => 'PC',
      sendText: (_) {}, prepare: () async => null, inject: (_, _, _) {}, release: () {});
    addTearDown(control.dispose);
    await tester.pumpWidget(MaterialApp(home: ScreenViewerScreen(controller: controller, control: control, peer: 'PC')));
    final frame = find.byType(ScreenFrameView);
    final area = find.byKey(const ValueKey('screen-viewer-tap-area'));
    final quality = find.byTooltip('Streaming quality');
    final initial = tester.widget(frame);
    final bounds = tester.getRect(frame);
    expect(quality.hitTestable(), findsOneWidget);
    await tester.tap(area);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(quality.hitTestable(), findsNothing);
    expect(tester.widget(frame), same(initial));
    expect(tester.getRect(frame), bounds);
    await tester.tap(area);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(quality.hitTestable(), findsOneWidget);
    expect(tester.widget(frame), same(initial));
    expect(tester.getRect(frame), bounds);
    expect(controller.state.value, ScreenShareState.viewing);
    await tester.tap(quality);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('High quality'), findsOneWidget);
    controller.reset();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('High quality'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
