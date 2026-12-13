/// A sharing device found on the local network. It carries no access token.
class NearbyDevice {
  const NearbyDevice({
    required this.address,
    required this.port,
    required this.name,
    required this.fingerprint,
  });

  final String address;
  final int port;
  final String name;
  final String fingerprint;

  @override
  bool operator ==(Object other) =>
      other is NearbyDevice &&
      other.address == address &&
      other.port == port &&
      other.name == name &&
      other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(address, port, name, fingerprint);
}
