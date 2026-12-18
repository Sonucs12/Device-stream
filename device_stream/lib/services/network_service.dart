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

/// IPv4 addresses on which other devices may reach this one.
Future<List<String>> localAddresses({bool allowVpn = false}) async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  return [
    for (final interface in interfaces)
      // Mobile data interfaces on Android are never offered.
      if (!Platform.isAndroid || (allowVpn
          ? !const ['rmnet', 'ccmni', 'pdp', 'wwan', 'cell', 'ccemni',
              'v4-rmnet', 'v6-rmnet', 'clat'].any(interface.name.toLowerCase().startsWith)
          : isAndroidLocalInterface(interface.name)))
        for (final address in interface.addresses)
          if (!address.isLoopback &&
              !address.isLinkLocal &&
              isAllowedAddress(address.address, allowVpn: allowVpn))
            address.address,
  ];
}

/// Scan local IPv4 interfaces, not cellular or VPN.
Future<List<String>> discoveryAddresses() async {
  final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return [
    for (final interface in interfaces)
      if (!Platform.isAndroid || isAndroidLocalInterface(interface.name))
        for (final address in interface.addresses)
          if (!address.isLoopback && !address.isLinkLocal &&
              isAllowedAddress(address.address, allowVpn: false))
            address.address,
  ];
}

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
