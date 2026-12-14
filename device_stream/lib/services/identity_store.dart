import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/tls_identity.dart';

/// Creates the certificate once and keeps it in the app's private folder.
class IdentityStore {
  IdentityStore._();

  static final instance = IdentityStore._();

  Future<TlsIdentity>? _identity;
  String? _fingerprint;

  /// Available as soon as this installation has started sharing or receiving.
  bool isOwnFingerprint(String candidate) => _fingerprint == candidate;

  Future<TlsIdentity> load() => _identity ??= _loadOrCreate().then((identity) {
    _fingerprint = identity.fingerprint;
    return identity;
  });

  Future<TlsIdentity> _loadOrCreate() async {
    final directory = await getApplicationSupportDirectory();
    final file = File(p.join(directory.path, 'identity.json'));
    try {
      final data = jsonDecode(await file.readAsString());
      final map = data as Map<String, dynamic>;
      return TlsIdentity(map['cert'] as String, map['key'] as String);
    } catch (_) {
      // First run, or the file is damaged.
    }
    final identity = await Isolate.run(TlsIdentity.generate);
    await directory.create(recursive: true);
    await file.writeAsString(
      jsonEncode({'cert': identity.certificatePem, 'key': identity.keyPem}),
    );
    return identity;
  }
}
