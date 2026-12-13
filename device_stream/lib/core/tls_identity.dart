import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';

/// This device's certificate. Others recognise it by its [fingerprint].
class TlsIdentity {
  TlsIdentity(this.certificatePem, this.keyPem)
      : fingerprint = sha256
            .convert(
              base64.decode(
                certificatePem
                    .split('\n')
                    .where((line) => !line.startsWith('-----'))
                    .map((line) => line.trim())
                    .join(),
              ),
            )
            .toString();

  /// Slow (a few seconds on a phone), so run it off the UI thread.
  factory TlsIdentity.generate() {
    final pair = CryptoUtils.generateRSAKeyPair();
    final privateKey = pair.privateKey as RSAPrivateKey;
    final publicKey = pair.publicKey as RSAPublicKey;
    final csr = X509Utils.generateRsaCsrPem(
      {'CN': 'DeviceStream'},
      privateKey,
      publicKey,
    );
    return TlsIdentity(
      X509Utils.generateSelfSignedCertificate(privateKey, csr, 3650),
      CryptoUtils.encodeRSAPrivateKeyToPem(privateKey),
    );
  }

  final String certificatePem;
  final String keyPem;
  final String fingerprint;

  SecurityContext get serverContext => SecurityContext()
    ..useCertificateChainBytes(utf8.encode(certificatePem))
    ..usePrivateKeyBytes(utf8.encode(keyPem));
}

/// Six digits that both people can compare to be sure nobody is in between.
String verificationCode(String fingerprint) {
  final value = int.parse(fingerprint.substring(0, 8), radix: 16) % 1000000;
  return value.toString().padLeft(6, '0');
}

/// An HTTPS client that trusts exactly one certificate and always connects
/// directly to the other device.
HttpClient newPinnedClient(String fingerprint) =>
    HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 4)
      ..findProxy = ((_) => 'DIRECT')
      ..badCertificateCallback = (certificate, _, _) =>
          sha256.convert(certificate.der).toString() == fingerprint;
