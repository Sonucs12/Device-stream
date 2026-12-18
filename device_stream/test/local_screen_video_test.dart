import 'dart:async';
import 'dart:convert';

import 'package:device_stream/controllers/screen_share_controller.dart';
import 'package:device_stream/services/local_screen_video.dart';
import 'package:flutter_test/flutter_test.dart';

const token = '0123456789abcdef0123456789abcdef';

class FakeVideo implements ScreenVideoSession {
  FakeVideo(this.id, this.source, this.send, this.failed, this.ended,
      {this.consent, this.error = false});
  final String id;
  final bool source;
  final void Function(Map<String, dynamic>) send;
  final void Function() failed, ended;
  final Completer<bool>? consent;
  final bool error;
  final received = <Map<String, dynamic>>[];
  int prepares = 0, offers = 0, closes = 0;

  @override
  Future<bool> prepareSource() async {
    prepares++;
    if (error) throw StateError('Encoder unavailable');
    return consent == null ? true : await consent!.future;
  }

  @override
  Future<void> publishOffer() async {
    offers++;
    send({'type': 'offer', 'sdp': 'fake'});
  }

  @override
  void receive(Map<String, dynamic> signal) => received.add(signal);

  @override
  void nativeStopped(String token) {
    if (token == id) ended();
  }

  @override
  Future<void> close() async { closes++; }
}

class Rig {
  Rig({bool video = true, Completer<bool>? consent, bool error = false}) {
    controller = ScreenShareController(
      canShare: true, connected: () => connected,
      peerName: () => 'Paired device',
      sendText: (message) => sent.add(Map<String, dynamic>.from(jsonDecode(message) as Map)),
      sendBinary: (_) {},
      startCapture: () async { jpegStarts++; return true; },
      stopCapture: () async {},
      videoFactory: video ? ({required id, required source, required send,
          required rendererChanged, required failed, required ended}) {
        final session = FakeVideo(id, source, send, failed, ended, consent: consent, error: error);
        sessions.add(session);
        return session;
      } : null,
    );
  }
  bool connected = true;
  int jpegStarts = 0;
  final sent = <Map<String, dynamic>>[];
  final sessions = <FakeVideo>[];
  late final ScreenShareController controller;

  void receive(String kind, [Map<String, dynamic> data = const {}]) =>
      controller.handleText(jsonEncode({'kind': kind, ...data}));

  Future<void> begin() async {
    controller.offer();
    receive('screen-accept');
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('only a capable accepted peer starts the native source', () async {
    final r = Rig();
    addTearDown(r.controller.dispose);
    r.controller.setPeerVideoSupported(true);
    r.receive('screen-accept');
    expect(r.sessions, isEmpty);
    r.controller.offer();
    expect(r.sessions, isEmpty);
    r.receive('screen-accept');
    await Future<void>.delayed(Duration.zero);
    expect(r.controller.state.value, ScreenShareState.sharing);
    expect(r.jpegStarts, 0);
    final video = r.sessions.single;
    expect(video.prepares, 1);
    expect(video.offers, 1);
    expect(r.sent.map((m) => m['kind']), ['screen-offer', 'screen-start', 'screen-rtc']);
    expect(r.sent[1]['video'], video.id);
    expect(r.sent[2]['session'], video.id);
    expect(r.controller.canSendFrame, isFalse);
    r.receive('screen-rtc', {'session': token, 'type': 'answer', 'sdp': 'stale'});
    expect(video.received, isEmpty);
    r.receive('screen-rtc', {'session': video.id, 'type': 'answer', 'sdp': 'valid'});
    expect(video.received.single['sdp'], 'valid');
    r.controller.reset();
    expect(video.closes, 1);
    video.send({'type': 'ice', 'candidate': 'late'});
    expect(r.sent.last['kind'], 'screen-rtc');
    expect(r.sent.last['type'], 'offer');
  });

  test('viewing rejects unapproved signals and never requests capture', () async {
    final r = Rig();
    addTearDown(r.controller.dispose);
    r.receive('screen-start', {'video': token});
    r.receive('screen-rtc', {'session': token, 'type': 'offer'});
    expect(r.sessions, isEmpty);
    r.receive('screen-offer');
    expect(r.sessions, isEmpty);
    await r.controller.answer(true);
    r.receive('screen-start', {'video': token});
    expect(r.controller.state.value, ScreenShareState.viewing);
    final video = r.sessions.single;
    expect(video.source, isFalse);
    expect(video.prepares, 0);
    r.receive('screen-rtc', {'session': token, 'type': 'offer'});
    expect(video.received.length, 1);
    r.receive('screen-rtc', {'session': 'old', 'type': 'ice'});
    expect(video.received.length, 1);
    await r.controller.stop();
    expect(video.closes, 1);
    r.receive('screen-rtc', {'session': token, 'type': 'offer'});
    expect(video.received.length, 1);
  });

  test('unsupported peers use JPEG and video failure allows an explicit compatible retry', () async {
    final legacy = Rig();
    addTearDown(legacy.controller.dispose);
    await legacy.begin();
    expect(legacy.jpegStarts, 1);
    expect(legacy.sessions, isEmpty);

    final modern = Rig(error: true);
    addTearDown(modern.controller.dispose);
    modern.controller.setPeerVideoSupported(true);
    await modern.begin();
    expect(modern.controller.state.value, ScreenShareState.idle);
    expect(modern.sessions.single.closes, 1);
    expect(modern.jpegStarts, 0); // No automatic second permission prompt.
    await modern.begin();
    expect(modern.jpegStarts, 1);
    expect(modern.controller.state.value, ScreenShareState.sharing);
  });

  test('late consent cannot publish a cancelled video session', () async {
    final consent = Completer<bool>();
    final r = Rig(consent: consent);
    addTearDown(r.controller.dispose);
    r.controller.setPeerVideoSupported(true);
    r.controller.offer();
    r.receive('screen-accept');
    expect(r.controller.state.value, ScreenShareState.starting);
    await r.controller.stop();
    consent.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(r.sessions.single.closes, 1);
    expect(r.sessions.single.offers, 0);
    expect(r.sent.any((m) => m['kind'] == 'screen-start'), isFalse);
  });

  test('only host ICE and video-only SDP are accepted', () {
    expect(LocalScreenVideo.hostCandidate('candidate:1 1 udp 123 192.168.1.2 4567 typ host'), isTrue);
    expect(LocalScreenVideo.hostCandidate('candidate:1 1 udp 123 192.168.1.2 4567 typ relay'), isFalse);
    expect(LocalScreenVideo.hostCandidate('candidate:1 1 udp 123 8.8.8.8 4567 typ host'), isFalse);
    expect(LocalScreenVideo.hostCandidate('candidate:1 1 udp 123 127.0.0.1 4567 typ host'), isFalse);
    expect(LocalScreenVideo.validVideoSdp('v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n'), isTrue);
    expect(LocalScreenVideo.validVideoSdp('v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n'), isFalse);
    expect(LocalScreenVideo.validVideoSdp('m=video 9 UDP/TLS/RTP/SAVPF 96\r\nm=application 9 UDP/DTLS/SCTP webrtc-datachannel'), isFalse);
  });
}
