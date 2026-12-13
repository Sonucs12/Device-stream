/// Everything a viewer needs to reach a host. Encoded in the QR code.
class PairingInfo {
  const PairingInfo({
    required this.hosts,
    required this.port,
    required this.code,
    required this.name,
    required this.fingerprint,
  });

  static const _scheme = 'devstream';

  /// A computer can have several network adapters, so all are listed.
  final List<String> hosts;
  final int port;
  /// One invitation code. Each device that uses it gets its own token.
  final String code;
  final String name;

  /// Identifies the host's certificate.
  final String fingerprint;

  String encode() => Uri(
        scheme: _scheme,
        host: 'pair',
        queryParameters: {
          'h': hosts.join(','),
          'p': '$port',
          't': code,
          'n': name,
          'f': fingerprint,
        },
      ).toString();

  /// Returns null when [text] is not a valid pairing link.
  static PairingInfo? tryParse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != _scheme || uri.host != 'pair') return null;
    final query = uri.queryParameters;
    final hosts =
        (query['h'] ?? '').split(',').where((h) => h.isNotEmpty).toList();
    final port = int.tryParse(query['p'] ?? '');
    final code = query['t'] ?? '';
    if (hosts.isEmpty || port == null || port < 1 || port > 65535) return null;
    final fingerprint = query['f'] ?? '';
    if (code.isEmpty || fingerprint.length != 64) return null;
    return PairingInfo(
      hosts: hosts,
      port: port,
      code: code,
      name: query['n'] ?? 'Device',
      fingerprint: fingerprint,
    );
  }
}
