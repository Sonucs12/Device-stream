class AppSettings {
  const AppSettings({
    required this.deviceName,
    this.discoverable = true,
    this.allowVpn = false,
    this.bluetooth = false,
    this.mobileData = false,
    this.port = 0,
    this.theme = 'system',
  });

  factory AppSettings.fromJson(Map<String, dynamic> json, AppSettings base) {
    final port = json['port'];
    return AppSettings(
      deviceName: json['deviceName'] as String? ?? base.deviceName,
      discoverable: json['discoverable'] as bool? ?? base.discoverable,
      allowVpn: json['allowVpn'] as bool? ?? base.allowVpn,
      bluetooth: json['bluetooth'] as bool? ?? base.bluetooth,
      mobileData: json['mobileData'] as bool? ?? base.mobileData,
      port: port is int && port >= 0 && port <= 65535 ? port : base.port,
      theme: json['theme'] as String? ?? base.theme,
    );
  }

  final String deviceName;

  /// Whether this device appears under "Nearby devices" while sharing.
  final bool discoverable;

  /// Whether VPN addresses may connect, for streaming over the internet.
  final bool allowVpn;

  /// Lets traffic use a Bluetooth network instead of Wi-Fi.
  final bool bluetooth;

  /// Whether downloads and updates may use mobile data.
  final bool mobileData;

  /// 0 picks a free port each time.
  final int port;

  /// "system", "light" or "dark".
  final String theme;

  AppSettings copyWith({
    String? deviceName,
    bool? discoverable,
    bool? allowVpn,
    bool? bluetooth,
    bool? mobileData,
    int? port,
    String? theme,
  }) =>
      AppSettings(
        deviceName: deviceName ?? this.deviceName,
        discoverable: discoverable ?? this.discoverable,
        allowVpn: allowVpn ?? this.allowVpn,
        bluetooth: bluetooth ?? this.bluetooth,
        mobileData: mobileData ?? this.mobileData,
        port: port ?? this.port,
        theme: theme ?? this.theme,
      );

  Map<String, dynamic> toJson() => {
        'deviceName': deviceName,
        'discoverable': discoverable,
        'allowVpn': allowVpn,
        'bluetooth': bluetooth,
        'mobileData': mobileData,
        'port': port,
        'theme': theme,
      };
}
