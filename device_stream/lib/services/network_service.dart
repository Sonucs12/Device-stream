import 'dart:io';

import '../core/network_rules.dart';

/// IPv4 addresses on which other devices may reach this one.
Future<List<String>> localAddresses({bool allowVpn = false}) async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  return [
    for (final interface in interfaces)
      // Mobile data interfaces on Android are never offered.
      if (!interface.name.startsWith('rmnet') &&
          !interface.name.startsWith('ccmni'))
        for (final address in interface.addresses)
          if (!address.isLoopback &&
              !address.isLinkLocal &&
              isAllowedAddress(address.address, allowVpn: allowVpn))
            address.address,
  ];
}

/// Nearby discovery needs an actual local IPv4 interface, not just a radio
/// being enabled. Android mobile-data and VPN interfaces are not scanned.
/// Tethering interfaces may exist even without internet connectivity.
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
  return const ['wlan', 'swlan', 'wifi', 'ap', 'softap', 'p2p', 'bt-pan',
    'btpan', 'bnep', 'pan', 'eth', 'usb', 'rndis'].any(value.startsWith);
}


/// Bounded local interface checks after returning from system settings.
/// Wi-Fi may need a moment to obtain an IP address. No discovery is sent.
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
