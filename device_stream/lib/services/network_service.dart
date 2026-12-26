import 'dart:io';

import '../core/network_rules.dart';

/// Check all interfaces to prevent self-pairing.
Future<bool> isOwnNetworkAddress(String value) async {
  final address = InternetAddress.tryParse(value);
  if (address == null) return false;
  if (address.isLoopback) return true;
  try {
    final interfaces = await NetworkInterface.list(
      type: address.type, includeLoopback: true, includeLinkLocal: true,
    );
    return interfaces.any((i) => i.addresses.any((a) => a.address == value));
  } catch (_) {
    // The certificate check on the client still prevents self-pairing.
    return false;
  }
}

/// Mirrors the process-wide routing preference set in DeviceStreamApp.
bool preferBluetoothPan = false;

bool isBluetoothPan(String name) {
  final lower = name.toLowerCase();
  return lower.contains('bluetooth') || lower.contains('bthpan') ||
      RegExp(r'^(bnep|bt-pan|bt_pan|btpan|btnet|bt-tether|bt)\d*$').hasMatch(lower);
}

// Windows can expose a renamed adapter or a GUID instead of its friendly
// name. Resolve the driver description once per interface configuration.
String? _adapterKey;
Future<Set<int>>? _panIndexes;

Future<Set<int>> _windowsPanIndexes(List<NetworkInterface> interfaces) {
  final key = interfaces.map((i) => '${i.index}:${i.name}').join('|');
  if (key != _adapterKey) {
    _adapterKey = key;
    _panIndexes = _readPanIndexes();
  }
  return _panIndexes!;
}

Future<Set<int>> _readPanIndexes() async {
  try {
    final shell = '${Platform.environment['SystemRoot']}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';
    final result = await Process.run(shell, [
      '-NoProfile', '-NonInteractive', '-Command',
      r'[System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | '
      r'Where-Object { $_.Description -match "Bluetooth|BthPan" } | '
      r'ForEach-Object { $_.GetIPProperties().GetIPv4Properties().Index }',
    ]).timeout(const Duration(seconds: 3));
    return result.stdout.toString().split(RegExp(r'\s+'))
        .map(int.tryParse).whereType<int>().toSet();
  } catch (_) {
    return <int>{};
  }
}

List<String> pairingAddresses(
  List<({String address, bool pan})> candidates, {required bool preferPan}
) {
  final usePan = preferPan && candidates.any((entry) => entry.pan);
  return [for (final entry in candidates) if (!usePan || entry.pan) entry.address];
}

/// Advertise the PAN endpoint when available so a QR code never tries an
/// unrelated Wi-Fi host first. Keep the ordinary routes when no PAN exists.
Future<List<String>> localAddresses({bool allowVpn = false}) async {
  final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  final prefer = preferBluetoothPan;
  final indexes = prefer && Platform.isWindows && interfaces.length > 1 &&
          !interfaces.any((i) => isBluetoothPan(i.name))
      ? await _windowsPanIndexes(interfaces)
      : const <int>{};
  return pairingAddresses([
    for (final interface in interfaces)
      if (!Platform.isAndroid || (allowVpn
          ? !const ['rmnet', 'ccmni', 'pdp', 'wwan', 'cell', 'ccemni',
              'v4-rmnet', 'v6-rmnet', 'clat'].any(interface.name.toLowerCase().startsWith)
          : isAndroidLocalInterface(interface.name)))
        for (final address in interface.addresses)
          if (!address.isLoopback && !address.isLinkLocal &&
              isAllowedAddress(address.address, allowVpn: allowVpn))
            (address: address.address,
             pan: isBluetoothPan(interface.name) || indexes.contains(interface.index)),
  ], preferPan: prefer);
}

Future<List<String>> discoveryAddresses() => localAddresses();

bool isAndroidLocalInterface(String name) {
  final value = name.toLowerCase();
  // Include vendor-specific hotspot names; exclude cellular and VPN.
  return !const ['rmnet', 'ccmni', 'pdp', 'wwan', 'cell', 'ccemni',
    'v4-rmnet', 'v6-rmnet', 'clat', 'tun', 'tap', 'wg', 'ipsec',
    'ppp', 'dummy', 'lo', 'sit', 'gre'].any(value.startsWith);
}


/// Wait briefly for an IP address without sending discovery.
Future<List<String>> waitForPairingAddresses(
  Future<List<String>> Function() lookup, {
  bool Function()? active,
  int attempts = 5,
  Duration interval = const Duration(milliseconds: 750),
}) async {
  for (var i = 0; i < attempts; i++) {
    if (active != null && !active()) return const [];
    final addresses = await lookup();
    if (active != null && !active()) return const [];
    if (addresses.isNotEmpty) return addresses;
    if (i + 1 < attempts) await Future<void>.delayed(interval);
  }
  return const [];
}
