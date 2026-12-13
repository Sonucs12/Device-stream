class AppSettings {
  const AppSettings({
    required this.deviceName,
    this.discoverable = true,
    this.allowVpn = false,
    this.port = 0,
    this.theme = 'system',
  });

  factory AppSettings.fromJson(Map<String, dynamic> json, AppSettings base) {
    final port = json['port'];
    return AppSettings(
      deviceName: json['deviceName'] as String? ?? base.deviceName,
      discoverable: json['discoverable'] as bool? ?? base.discoverable,
      allowVpn: json['allowVpn'] as bool? ?? base.allowVpn,
      port: port is int && port >= 0 && port <= 65535 ? port : base.port,
      theme: json['theme'] as String? ?? base.theme,
    );
  }

  final String deviceName;

  /// Whether this device appears under "Nearby devices" while sharing.
  final bool discoverable;

  /// Whether VPN addresses may connect, for streaming over the internet.
  final bool allowVpn;

  /// 0 picks a free port each time.
  final int port;

  /// "system", "light" or "dark".
  final String theme;

  AppSettings copyWith({
    String? deviceName,
    bool? discoverable,
    bool? allowVpn,
    int? port,
    String? theme,
  }) =>
      AppSettings(
        deviceName: deviceName ?? this.deviceName,
        discoverable: discoverable ?? this.discoverable,
        allowVpn: allowVpn ?? this.allowVpn,
        port: port ?? this.port,
        theme: theme ?? this.theme,
      );

  Map<String, dynamic> toJson() => {
        'deviceName': deviceName,
        'discoverable': discoverable,
        'allowVpn': allowVpn,
        'port': port,
        'theme': theme,
      };
}
