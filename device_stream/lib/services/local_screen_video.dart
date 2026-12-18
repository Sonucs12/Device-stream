import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/network_rules.dart';

/// One consented, encrypted, direct LAN video session. Signaling is provided
/// by the existing authenticated Ecosystem connection; no ICE servers, relays,
/// camera, microphone, recording, or external signaling service are used.
abstract interface class ScreenVideoSession {
  Future<bool> prepareSource();
  Future<void> publishOffer();
  void receive(Map<String, dynamic> signal);
  void nativeStopped(String token);
  Future<void> close();
}

typedef ScreenVideoFactory = ScreenVideoSession Function({
  required String id,
  required bool source,
  required void Function(Map<String, dynamic>) send,
  required void Function(RTCVideoRenderer?) rendererChanged,
  required void Function() failed,
  required void Function() ended,
});

class LocalScreenVideo implements ScreenVideoSession {
  LocalScreenVideo({required this.id, required this.source,
    required this.send, required this.rendererChanged,
    required this.failed, required this.ended, required this.native}) {
    if (!source) _armTimeout();
  }

  final String id;
  final bool source;
  final MethodChannel native;
  final void Function(Map<String, dynamic>) send;
  final void Function(RTCVideoRenderer?) rendererChanged;
  final void Function() failed, ended;

  RTCPeerConnection? _peer;
  MediaStream? _local;
  RTCVideoRenderer? _renderer;
  bool _closed = false, _reported = false, _localSent = false;
  bool _remoteSet = false, _offered = false, _rendered = false;
  final _localIce = <Map<String, dynamic>>[];
  final _remoteIce = <RTCIceCandidate>[];
  Future<void> _signals = Future<void>.value();
  Timer? _timeout;
  int _received = 0;

  bool get _active => !_closed && !_reported;

  static bool hostCandidate(String candidate) {
    final parts = candidate.trim().split(RegExp(r'\s+'));
    if (parts.length < 8 || !parts.first.startsWith('candidate:') ||
        parts[6] != 'typ' || parts[7] != 'host') return false;
    final address = InternetAddress.tryParse(parts[4]);
    final port = int.tryParse(parts[5]);
    // Match Ecosystem's existing IPv4 local-network policy. Do not allow
    // public addresses, relays, loopback, VPNs or unverified DNS endpoints.
    return address != null && address.type == InternetAddressType.IPv4 &&
        !address.isLoopback && isAllowedAddress(address.address, allowVpn: false) &&
        port != null && port > 0 && port <= 65535;
  }

  void _fail() {
    if (!_active) return;
    _reported = true;
    failed();
  }

  void _end() {
    if (!_active) return;
    _reported = true;
    ended();
  }

  void _armTimeout([Duration duration = const Duration(seconds: 15)]) {
    _timeout?.cancel();
    _timeout = Timer(duration, _fail);
  }

  Future<RTCPeerConnection?> _createPeer() async {
    final pc = await createPeerConnection(<String, dynamic>{
      'iceServers': <Map<String, dynamic>>[],
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
    });
    if (!_active) {
      await pc.close();
      await pc.dispose();
      return null;
    }
    _peer = pc;
    pc.onIceCandidate = (candidate) {
      final text = candidate.candidate;
      if (!_active || text == null || !hostCandidate(text)) return;
      final signal = <String, dynamic>{'type': 'ice', 'candidate': text,
        'mid': candidate.sdpMid, 'line': candidate.sdpMLineIndex};
      if (_localSent) {
        send(signal);
      } else if (_localIce.length < 128) {
        _localIce.add(signal);
      }
    };
    pc.onConnectionState = (state) {
      if (!_active) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _fail();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected && (source || _rendered)) {
        _timeout?.cancel();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        _armTimeout(const Duration(seconds: 8));
      }
    };
    return pc;
  }

  @override
  Future<bool> prepareSource() async {
    if (!source || !_active) return false;
    // Android 14+ requires consent, then a ready mediaProjection foreground
    // service, then getDisplayMedia. Never prompt or start capture on a viewer.
    if (Platform.isAndroid) {
      final granted = await Helper.requestCapturePermission();
      if (!granted || !_active) return false;
      final ready = await native.invokeMethod<bool>('startRtcScreenService', id);
      if (!_active) {
        await _stopForeground();
        return false;
      }
      if (ready != true) throw StateError('Screen service unavailable');
    }
    if (!_active) return false;
    final video = <String, dynamic>{
      'mandatory': <String, dynamic>{'frameRate': 30.0},
    };
    if (Platform.isWindows) {
      final screens = await desktopCapturer.getSources(types: [SourceType.Screen]);
      if (!_active) return false;
      // The existing consent promises the primary display. Do not guess
      // which monitor is primary on a multi-monitor desktop; use the
      // existing primary-display JPEG path on an explicit retry instead.
      if (screens.length != 1) throw StateError('A single display is required for native video');
      video['deviceId'] = {'exact': screens.first.id};
    }
    final stream = await navigator.mediaDevices.getDisplayMedia({
      'video': video, 'audio': false,
    });
    if (!_active) {
      await _disposeStream(stream);
      return false;
    }
    _local = stream;
    final tracks = stream.getVideoTracks();
    if (tracks.isEmpty) throw StateError('No display track');
    final track = tracks.first;
    track.onEnded = _end;
    // No microphone or system audio is requested or sent.
    for (final audio in stream.getAudioTracks()) {
      await audio.stop();
    }
    final pc = await _createPeer();
    if (pc == null || !_active) return false;
    await pc.addTrack(track, stream);
    if (!_active) return false;
    for (final transceiver in await pc.getTransceivers()) {
      if (!_active) return false;
      await transceiver.setDirection(TransceiverDirection.SendOnly);
    }
    // Prefer H.264 where available, while retaining other supported codecs.
    // Native WebRTC selects the actual hardware/software implementation.
    try {
      final caps = await getRtpSenderCapabilities('video');
      final codecs = caps.codecs ?? <RTCRtpCodecCapability>[];
      final h264 = codecs.where((c) => c.mimeType.toLowerCase() == 'video/h264').toList();
      if (h264.isNotEmpty && _active) {
        final ordered = [...h264, ...codecs.where((c) => c.mimeType.toLowerCase() != 'video/h264')];
        for (final t in await pc.getTransceivers()) {
          if (!_active) return false;
          await t.setCodecPreferences(ordered);
        }
      }
    } catch (_) {
      // Codec preferences are optional on older drivers.
    }
    return _active;
  }

  Future<void> _sendDescription(RTCSessionDescription description, String type) async {
    final pc = _peer;
    if (pc == null || !_active) return;
    await pc.setLocalDescription(description);
    if (!_active) return;
    final sdp = description.sdp;
    if (sdp == null || sdp.isEmpty) throw StateError('Missing video description');
    send({'type': type, 'sdp': sdp});
    _localSent = true;
    for (final candidate in _localIce) {
      if (_active) send(candidate);
    }
    _localIce.clear();
  }

  @override
  Future<void> publishOffer() async {
    if (!source || !_active || _offered) return;
    _offered = true;
    _armTimeout();
    try {
      final pc = _peer;
      if (pc == null) throw StateError('Missing video peer');
      final offer = await pc.createOffer({'offerToReceiveAudio': false, 'offerToReceiveVideo': false});
      await _sendDescription(offer, 'offer');
    } catch (_) { _fail(); }
  }

  /// Accept only one video media section and host candidates. No data channel
  /// or audio negotiation is necessary for this one-way screen share.
  static bool validVideoSdp(String sdp) {
    if (sdp.isEmpty || sdp.length > 48000) return false;
    final media = sdp.split(RegExp(r'\r?\n')).where((line) => line.startsWith('m=')).toList();
    return media.length == 1 && media.single.startsWith('m=video ') &&
      !sdp.split(RegExp(r'\r?\n')).any((line) =>
        line.startsWith('a=candidate:') && !hostCandidate(line.substring(2)));
  }

  @override
  void receive(Map<String, dynamic> signal) {
    if (!_active) return;
    // A bounded, serialized signaling queue prevents ICE/SDP races and
    // cannot run against a replacement session after close.
    if (++_received > 256) { _fail(); return; }
    _signals = _signals.then((_) async {
      if (_active) await _receive(signal);
    }).catchError((Object _) { _fail(); });
  }

  Future<void> _receive(Map<String, dynamic> signal) async {
    final type = signal['type'];
    if (type == 'ready' && source && _remoteSet) {
      _timeout?.cancel();
      return;
    }
    if (type == 'ice') {
      final text = signal['candidate'];
      final mid = signal['mid'], line = signal['line'];
      if (text is! String || text.length > 2048 || !hostCandidate(text) ||
          (mid != null && mid is! String) || (line != null && line is! int)) return;
      final candidate = RTCIceCandidate(text, mid as String?, line as int?);
      if (_remoteSet && _peer != null) {
        await _peer!.addCandidate(candidate);
      } else if (_remoteIce.length < 128) {
        _remoteIce.add(candidate);
      }
      return;
    }
    final sdp = signal['sdp'];
    if (sdp is! String || !validVideoSdp(sdp) || _remoteSet) return;
    if (type == 'offer' && !source && !_offered) {
      _offered = true;
      _armTimeout();
      final pc = await _createPeer();
      if (pc == null || !_active) return;
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      if (!_active) { await renderer.dispose(); return; }
      _renderer = renderer;
      renderer.onFirstFrameRendered = () {
        if (_active && !_rendered) {
          _rendered = true;
          _timeout?.cancel();
          send({'type': 'ready'});
        }
      };
      pc.onTrack = (event) {
        if (!_active || event.track.kind != 'video' || event.streams.isEmpty) return;
        renderer.srcObject = event.streams.first;
        rendererChanged(renderer);
      };
      await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
      if (!_active) return;
      await _flushRemoteIce(pc);
      if (!_active) return;
      final answer = await pc.createAnswer({'offerToReceiveAudio': false, 'offerToReceiveVideo': true});
      await _sendDescription(answer, 'answer');
    } else if (type == 'answer' && source && _offered) {
      final pc = _peer;
      if (pc == null) return;
      await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
      if (_active) await _flushRemoteIce(pc);
      if (_active) await _limitSender(pc);
    }
  }

  // Let native congestion control choose a lower bitrate/resolution as
  // needed. Only cap the maximum, rather than forcing a fixed bitrate.
  Future<void> _limitSender(RTCPeerConnection pc) async {
    try {
      for (final sender in await pc.getSenders()) {
        if (!_active || sender.track?.kind != 'video') continue;
        final parameters = sender.parameters;
        final encodings = parameters.encodings;
        if (encodings == null || encodings.isEmpty) continue;
        for (final encoding in encodings) {
          encoding.maxFramerate = 30;
          encoding.maxBitrate = 4500000;
        }
        await sender.setParameters(parameters);
      }
    } catch (_) { /* Optional on older native drivers. */ }
  }

  Future<void> _flushRemoteIce(RTCPeerConnection pc) async {
    _remoteSet = true;
    for (final candidate in _remoteIce) {
      if (!_active) break;
      await pc.addCandidate(candidate);
    }
    _remoteIce.clear();
  }

  @override
  void nativeStopped(String token) {
    if (source && token == id) _end();
  }

  static Future<void> _cleanup(Future<void> Function() action) async {
    try { await action().timeout(const Duration(seconds: 3)); } catch (_) {}
  }

  static Future<void> _disposeStream(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      track.onEnded = null;
      try { track.enabled = false; } catch (_) {}
      await _cleanup(track.stop);
    }
    await _cleanup(stream.dispose);
  }

  Future<void> _stopForeground() async {
    if (source && Platform.isAndroid) {
      await _cleanup(() => native.invokeMethod<void>('stopRtcScreenService', id));
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timeout?.cancel();
    _localIce.clear();
    _remoteIce.clear();
    final renderer = _renderer;
    _renderer = null;
    if (renderer != null) {
      rendererChanged(null);
      try { renderer.srcObject = null; } catch (_) {}
    }
    final stream = _local;
    _local = null;
    final pc = _peer;
    _peer = null;
    // Disable the source and terminate network transmission before waiting
    // for capture resources to release. No late frame may outlive the share.
    if (stream != null) {
      for (final track in stream.getTracks()) {
        track.onEnded = null;
        try { track.enabled = false; } catch (_) {}
      }
    }
    try {
      if (pc != null) await _cleanup(pc.close);
      if (stream != null) await _disposeStream(stream);
      if (pc != null) await _cleanup(pc.dispose);
      if (renderer != null) await _cleanup(renderer.dispose);
    } finally {
      await _stopForeground();
    }
  }
}
