import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../client/remote_client.dart';
import '../core/pairing_cancellation.dart';
export '../core/pairing_cancellation.dart';
import '../models/nearby_device.dart';
import '../models/pairing_info.dart';
import 'identity_store.dart';

/// A private id of this installation, different for every host. It lets a host
/// recognise a device that was renamed.
Future<String?> _deviceIdFor(String hostFingerprint) async {
  try {
    final identity = await IdentityStore.instance.load();
    final source = '${identity.keyPem}|$hostFingerprint';
    return sha256.convert(utf8.encode(source)).toString();
  } catch (_) {
    return null;
  }
}

Future<RemoteClient> joinShare(PairingInfo invite, String myName) async =>
    RemoteClient.join(
      invite,
      myName,
      deviceId: await _deviceIdFor(invite.fingerprint),
    );

Future<RemoteClient> requestShare(NearbyDevice device, String myName, {PairingCancellation? cancellation}) async =>
    RemoteClient.request(
      device,
      myName,
      deviceId: await _deviceIdFor(device.fingerprint),
      cancellation: cancellation,
    );
