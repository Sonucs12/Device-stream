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
        final packet = socket.receive();
        if (packet == null) return;
        if (utf8.decode(packet.data, allowMalformed: true) != _query) return;
        socket.send(reply, packet.address, packet.port);
      },
      onError: (Object _) {},
    );
    return DiscoveryResponder._(socket);
  }

  void stop() => _socket.close();
}

/// Viewer side: asks repeatedly and reports the devices that answer.
class DeviceFinder {
  DeviceFinder(this.onChanged);

  final void Function(List<NearbyDevice> devices) onChanged;

  final _seen = <NearbyDevice, DateTime>{};
  List<NearbyDevice> _last = const [];
  RawDatagramSocket? _socket;
  Timer? _timer;
  bool _stopped = false;

  Future<void> start() async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    if (_stopped) {
      socket.close();
      return;
    }
    _socket = socket..broadcastEnabled = true;
    socket.listen(
      (event) {
        if (event == RawSocketEvent.read) _read(socket);
      },
      onError: (Object _) {},
    );
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _ask());
    await _ask();
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
    _socket?.close();
  }

  Future<void> _ask() async {
    final oldest = DateTime.now().subtract(const Duration(seconds: 7));
    _seen.removeWhere((_, time) => time.isBefore(oldest));
    _report();

    final own = await localAddresses();
    // A hotspot often ignores the global address, so each subnet is asked too.
    final targets = {
      '255.255.255.255',
      for (final a in own) '${a.substring(0, a.lastIndexOf('.'))}.255',
    };
    for (final target in targets) {
      if (_stopped) return;
      try {
        _socket?.send(
          utf8.encode(_query),
          InternetAddress(target),
          discoveryPort,
        );
      } on SocketException {
        // That network does not allow broadcast.
      }
    }
  }

  Future<void> _read(RawDatagramSocket socket) async {
    final packet = socket.receive();
    if (packet == null) return;
    try {
      final data = jsonDecode(utf8.decode(packet.data)) as Map<String, dynamic>;
      if (data['app'] != 'devicestream') return;
      final device = NearbyDevice(
        address: packet.address.address,
        port: data['port'] as int,
        name: data['name'] as String,
        fingerprint: data['fp'] as String,
      );
      if ((await localAddresses()).contains(device.address)) return;
      if (_stopped) return;
      _seen[device] = DateTime.now();
      _report();
    } catch (_) {
      // Not one of our replies.
    }
  }

  void _report() {
    if (_stopped) return;
    final devices = _seen.keys.toList()
      ..sort((a, b) => a.address.compareTo(b.address));
    var same = devices.length == _last.length;
    for (var i = 0; same && i < devices.length; i++) {
      same = devices[i] == _last[i];
    }
    if (same) return;
    _last = devices;
    onChanged(devices);
  }
}
