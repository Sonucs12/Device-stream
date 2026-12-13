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
