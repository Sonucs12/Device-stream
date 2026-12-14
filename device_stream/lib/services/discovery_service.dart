import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/nearby_device.dart';
import 'network_service.dart';

/// Finds sharing devices with UDP broadcast. It works on any local network or
/// hotspot and needs neither internet nor location.
const discoveryPort = 45454;
const _query = 'devicestream?';

/// Host side: answers "who is sharing?" questions.
class DiscoveryResponder {
  DiscoveryResponder._(this._socket);

  final RawDatagramSocket _socket;

  static Future<DiscoveryResponder> start({
    required String name,
    required int serverPort,
    required String fingerprint,
  }) async {
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
    );
    final reply = utf8.encode(
      jsonEncode({
        'app': 'devicestream',
        'name': name,
        'port': serverPort,
        'fp': fingerprint,
      }),
    );
    socket.listen(
      (event) {
        if (event != RawSocketEvent.read) return;
        Datagram? packet;
        while ((packet = socket.receive()) != null) {
          final request = packet!;
          if (utf8.decode(request.data, allowMalformed: true) == _query) {
            try {
              socket.send(reply, request.address, request.port);
            } on SocketException {
              // A network may disappear before we answer.
            }
          }
        }
      },
      onError: (Object _) {},
    );
    return DiscoveryResponder._(socket);
  }

  void stop() => _socket.close();
}

enum DiscoveryState { checking, searching, noNetwork, complete, failed }

/// Runs a finite sequence of probes, checking the local interface before each.
/// The wait after the final probe lets its replies arrive before closing.
Future<DiscoveryState> runDiscoveryRounds({
  required Future<List<String>> Function() addresses,
  required Future<void> Function(List<String>) probe,
  required bool Function() active,
  Duration interval = const Duration(seconds: 2),
}) async {
  for (var attempt = 0; attempt < 3 && active(); attempt++) {
    final own = await addresses();
    if (!active()) break;
    if (own.isEmpty) return DiscoveryState.noNetwork;
    await probe(own);
    if (!active()) break;
    await Future<void>.delayed(interval);
  }
  return DiscoveryState.complete;
}

/// One cancellable scan session, at most three broadcast rounds.
class DeviceFinder {
  DeviceFinder(this.onChanged, {this.onState, this.addressLookup = discoveryAddresses});

  final void Function(List<NearbyDevice>) onChanged;
  final void Function(DiscoveryState)? onState;
  final Future<List<String>> Function() addressLookup;
  final _seen = <NearbyDevice>{};
  List<String> _own = const [];
  RawDatagramSocket? _socket;
  bool _stopped = false;
  bool _started = false;

  Future<void> start() async {
    if (_started || _stopped) return;
    _started = true;
    onState?.call(DiscoveryState.checking);
    try {
      final state = await runDiscoveryRounds(
        addresses: addressLookup,
        active: () => !_stopped,
        probe: _ask,
      );
      if (!_stopped) onState?.call(state);
    } catch (_) {
      if (!_stopped) onState?.call(DiscoveryState.failed);
    } finally {
      _socket?.close();
      _socket = null;
      _stopped = true;
    }
  }

  void stop() {
    _stopped = true;
    _socket?.close();
    _socket = null;
  }

  Future<void> _ask(List<String> own) async {
    _own = own;
    if (_socket == null) {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      if (_stopped) {
        socket.close();
        return;
      }
      _socket = socket..broadcastEnabled = true;
      socket.listen((event) {
        if (event == RawSocketEvent.read) {
          Datagram? packet;
          while ((packet = socket.receive()) != null) {
            _read(packet!);
          }
        }
      }, onError: (Object _) {});
      onState?.call(DiscoveryState.searching);
    }
    if (_stopped) return;
    final targets = {
      '255.255.255.255',
      for (final a in own) '${a.substring(0, a.lastIndexOf('.'))}.255',
    };
    for (final target in targets) {
      try {
        _socket?.send(utf8.encode(_query), InternetAddress(target), discoveryPort);
      } on SocketException {
        // This network may not allow broadcast.
      }
    }
  }

  void _read(Datagram packet) {
    if (_stopped) return;
    try {
      final data = jsonDecode(utf8.decode(packet.data)) as Map<String, dynamic>;
      if (data['app'] != 'devicestream') return;
      final device = NearbyDevice(
        address: packet.address.address,
        port: data['port'] as int,
        name: data['name'] as String,
        fingerprint: data['fp'] as String,
      );
      if (_own.contains(device.address) || !_seen.add(device)) return;
      final devices = _seen.toList()..sort((a, b) => a.address.compareTo(b.address));
      onChanged(devices);
    } catch (_) {
      // Not one of our replies.
    }
  }
}
