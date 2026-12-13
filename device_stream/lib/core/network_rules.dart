/// Which addresses may talk to this app. Public internet addresses never may.
bool isAllowedAddress(String address, {required bool allowVpn}) {
  // IPv4 clients can arrive in the mapped form "::ffff:192.168.1.2".
  final text = address.startsWith('::ffff:') ? address.substring(7) : address;
  final parts = text.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((n) => n == null)) return false;
  final a = parts[0]!;
  final b = parts[1]!;
  if (a == 10 || a == 127) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a == 169 && b == 254) return true;
  // 100.64.0.0/10 is used by VPNs such as Tailscale.
  return allowVpn && a == 100 && b >= 64 && b <= 127;
}

/// VPN addresses (100.64.0.0/10) are the only ones whose traffic can travel
/// over mobile data.
bool isVpnAddress(String address) =>
    !isAllowedAddress(address, allowVpn: false) &&
    isAllowedAddress(address, allowVpn: true);
