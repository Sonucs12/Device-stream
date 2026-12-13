/// Shown as a QR code by a device that is waiting for a share to be sent to it.
class ReceiveInfo {
  const ReceiveInfo({
    required this.hosts,
    required this.port,
    required this.key,
    required this.fingerprint,
  });

  final List<String> hosts;
  final int port;
  final String key;
  final String fingerprint;

  String encode() => Uri(
        scheme: 'devstream',
        host: 'receive',
        queryParameters: {
          'h': hosts.join(','),
          'p': '$port',
          'k': key,
          'f': fingerprint,
        },
      ).toString();

  static ReceiveInfo? tryParse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'devstream' || uri.host != 'receive') {
      return null;
    }
    final query = uri.queryParameters;
    final hosts =
        (query['h'] ?? '').split(',').where((h) => h.isNotEmpty).toList();
    final port = int.tryParse(query['p'] ?? '');
    final key = query['k'] ?? '';
    if (hosts.isEmpty || port == null || port < 1 || port > 65535) return null;
    final fingerprint = query['f'] ?? '';
    if (key.isEmpty || fingerprint.length != 64) return null;
    return ReceiveInfo(
      hosts: hosts,
      port: port,
      key: key,
      fingerprint: fingerprint,
    );
  }
}
