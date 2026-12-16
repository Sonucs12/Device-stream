class AppSettings {
  const AppSettings({
    required this.deviceName,
    this.discoverable = true,
    this.allowVpn = false,
    this.bluetooth = false,
    this.mobileData = false,
    this.mobileDataForUpdates = false,
    this.port = 0,
    this.maxDevices = 5,
    this.theme = 'system',
    this.installationAnalytics = false,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json, AppSettings base) {
    final port = json['port'];
    final limit = json['maxDevices'];
    return AppSettings(
      deviceName: json['deviceName'] as String? ?? base.deviceName,
      discoverable: json['discoverable'] as bool? ?? base.discoverable,
      allowVpn: json['allowVpn'] as bool? ?? base.allowVpn,
      bluetooth: json['bluetooth'] as bool? ?? base.bluetooth,
      mobileData: json['mobileData'] as bool? ?? base.mobileData,
      // Preserve the old shared preference when upgrading existing installs.
      mobileDataForUpdates: json['mobileDataForUpdates'] as bool? ??
          json['mobileData'] as bool? ??
          base.mobileDataForUpdates,
      port: port is int && port >= 0 && port <= 65535 ? port : base.port,
      maxDevices: limit is int && limit >= 1 && limit <= maxLimit
          ? limit
          : base.maxDevices,
      theme: json['theme'] as String? ?? base.theme,
      installationAnalytics: json['installationAnalytics'] == true,
    );
  }

  static const maxLimit = 20;

  /// How many devices may be connected to this one at the same time.
  final int maxDevices;

  final String deviceName;

  /// Whether this device appears under "Nearby devices" while sharing.
  final bool discoverable;

  /// Whether VPN addresses may connect, for streaming over the internet.
  final bool allowVpn;

  /// Lets traffic use a Bluetooth network instead of Wi-Fi.
  final bool bluetooth;

  /// Whether file downloads over a VPN may use mobile data.
  final bool mobileData;

  /// Whether app updates may use mobile or metered data without asking.
  final bool mobileDataForUpdates;

  /// 0 picks a free port each time.
  final int port;

  /// "system", "light" or "dark".
  final String theme;

  /// Explicit opt-in for minimal installation statistics, never file contents.
  final bool installationAnalytics;

  AppSettings copyWith({
    String? deviceName,
    bool? discoverable,
    bool? allowVpn,
    bool? bluetooth,
    bool? mobileData,
    bool? mobileDataForUpdates,
    int? port,
    int? maxDevices,
    String? theme,
    bool? installationAnalytics,
  }) =>
      AppSettings(
        deviceName: deviceName ?? this.deviceName,
        discoverable: discoverable ?? this.discoverable,
        allowVpn: allowVpn ?? this.allowVpn,
        bluetooth: bluetooth ?? this.bluetooth,
        mobileData: mobileData ?? this.mobileData,
        mobileDataForUpdates: mobileDataForUpdates ?? this.mobileDataForUpdates,
        port: port ?? this.port,
        maxDevices: maxDevices ?? this.maxDevices,
        theme: theme ?? this.theme,
        installationAnalytics: installationAnalytics ?? this.installationAnalytics,
      );

  Map<String, dynamic> toJson() => {
        'deviceName': deviceName,
        'discoverable': discoverable,
        'allowVpn': allowVpn,
        'bluetooth': bluetooth,
        'mobileData': mobileData,
        'mobileDataForUpdates': mobileDataForUpdates,
        'port': port,
        'maxDevices': maxDevices,
        'theme': theme,
        'installationAnalytics': installationAnalytics,
      };
}
