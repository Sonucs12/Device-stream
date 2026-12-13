/// Everything a viewer needs to reach a host. Encoded in the QR code.
class PairingInfo {
  const PairingInfo({
    required this.hosts,
    required this.port,
    required this.token,
    required this.name,
  });

  static const _scheme = 'devstream';

  /// A computer can have several network adapters, so all are listed.
  final List<String> hosts;
  final int port;
  final String token;
  final String name;

  String encode() => Uri(
        scheme: _scheme,
        host: 'pair',
        queryParameters: {
          'h': hosts.join(','),
          'p': '$port',
          't': token,
          'n': name,
        },
      ).toString();

  /// Returns null when [text] is not a valid pairing link.
  static PairingInfo? tryParse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != _scheme) return null;
    final query = uri.queryParameters;
    final hosts =
        (query['h'] ?? '').split(',').where((h) => h.isNotEmpty).toList();
    final port = int.tryParse(query['p'] ?? '');
    final token = query['t'] ?? '';
    if (hosts.isEmpty || port == null || port < 1 || port > 65535) return null;
    if (token.isEmpty) return null;
    return PairingInfo(
      hosts: hosts,
      port: port,
      token: token,
      name: query['n'] ?? 'Device',
    );
  }
}
