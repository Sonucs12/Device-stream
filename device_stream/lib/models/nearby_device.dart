/// A sharing device found on the local network. It carries no access token.
class NearbyDevice {
  const NearbyDevice({
    required this.address,
    required this.port,
    required this.name,
  });

  final String address;
  final int port;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is NearbyDevice &&
      other.address == address &&
      other.port == port &&
      other.name == name;

  @override
  int get hashCode => Object.hash(address, port, name);
}
