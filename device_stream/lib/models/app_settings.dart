class AppSettings {
  const AppSettings({
    required this.deviceName,
    this.discoverable = true,
    this.allowVpn = false,
    this.bluetooth = false,
    this.mobileData = false,
    this.autoDownloadUpdates = false,
    this.port = 0,
    this.maxDevices = maxLimit,
    this.theme = 'system',
    this.installationAnalytics = false,
    this.ecosystemClipboardSync = true,
    this.ecosystemScreenshotSync = true,
    this.ecosystemAutoReconnect = true,
    this.ecosystemCopyReceived = true,
    this.pointerSpeed = 1.0,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json, AppSettings base) {
    final port = json['port'];
    final speed = json['pointerSpeed'];
    final limit = json['maxDevices'];
    return AppSettings(
      deviceName: json['deviceName'] as String? ?? base.deviceName,
      discoverable: json['discoverable'] as bool? ?? base.discoverable,
      allowVpn: json['allowVpn'] as bool? ?? base.allowVpn,
      bluetooth: json['bluetooth'] as bool? ?? base.bluetooth,
      mobileData: json['mobileData'] as bool? ?? base.mobileData,
      // An old metered-data permission is not consent to automatic downloads.
      autoDownloadUpdates: json['autoDownloadUpdates'] as bool? ?? base.autoDownloadUpdates,
      port: port is int && port >= 0 && port <= 65535 ? port : base.port,
      maxDevices: limit is int ? limit.clamp(1, maxLimit).toInt() : base.maxDevices,
      theme: json['theme'] as String? ?? base.theme,
      installationAnalytics: json['installationAnalytics'] == true,
      ecosystemClipboardSync: json['ecosystemClipboardSync'] as bool? ?? base.ecosystemClipboardSync,
      ecosystemScreenshotSync: json['ecosystemScreenshotSync'] as bool? ?? base.ecosystemScreenshotSync,
      ecosystemAutoReconnect: json['ecosystemAutoReconnect'] as bool? ?? base.ecosystemAutoReconnect,
      pointerSpeed: speed is num && speed.isFinite
          ? speed.clamp(0.5, 3.0).toDouble()
          : base.pointerSpeed,
      ecosystemCopyReceived: json['ecosystemCopyReceived'] as bool? ?? base.ecosystemCopyReceived,
    );
  }

  static const maxLimit = 4;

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

  /// Automatically download newer app builds on launch; installation is manual.
  final bool autoDownloadUpdates;

  /// 0 picks a free port each time.
  final int port;

  /// "system", "light" or "dark".
  final String theme;

  /// Explicit opt-in for minimal installation statistics, never file contents.
  final bool installationAnalytics;

  // Preferences only; no sync starts before Ecosystem is explicitly enabled.
  final bool ecosystemClipboardSync;
  final bool ecosystemScreenshotSync;
  final bool ecosystemAutoReconnect;
  final bool ecosystemCopyReceived;
  final double pointerSpeed;

  AppSettings copyWith({
    String? deviceName,
    bool? discoverable,
    bool? allowVpn,
    bool? bluetooth,
    bool? mobileData,
    bool? autoDownloadUpdates,
    int? port,
    int? maxDevices,
    String? theme,
    bool? installationAnalytics,
    bool? ecosystemClipboardSync,
    bool? ecosystemScreenshotSync,
    bool? ecosystemAutoReconnect,
    bool? ecosystemCopyReceived,
    double? pointerSpeed,
  }) =>
      AppSettings(
        deviceName: deviceName ?? this.deviceName,
        discoverable: discoverable ?? this.discoverable,
        allowVpn: allowVpn ?? this.allowVpn,
        bluetooth: bluetooth ?? this.bluetooth,
        mobileData: mobileData ?? this.mobileData,
        autoDownloadUpdates: autoDownloadUpdates ?? this.autoDownloadUpdates,
        port: port ?? this.port,
        maxDevices: (maxDevices ?? this.maxDevices).clamp(1, maxLimit).toInt(),
        theme: theme ?? this.theme,
        installationAnalytics: installationAnalytics ?? this.installationAnalytics,
        ecosystemClipboardSync: ecosystemClipboardSync ?? this.ecosystemClipboardSync,
        ecosystemScreenshotSync: ecosystemScreenshotSync ?? this.ecosystemScreenshotSync,
        ecosystemAutoReconnect: ecosystemAutoReconnect ?? this.ecosystemAutoReconnect,
        pointerSpeed: pointerSpeed ?? this.pointerSpeed,
        ecosystemCopyReceived: ecosystemCopyReceived ?? this.ecosystemCopyReceived,
      );

  Map<String, dynamic> toJson() => {
        'deviceName': deviceName,
        'discoverable': discoverable,
        'allowVpn': allowVpn,
        'bluetooth': bluetooth,
        'mobileData': mobileData,
        'autoDownloadUpdates': autoDownloadUpdates,
        'port': port,
        'maxDevices': maxDevices,
        'theme': theme,
        'installationAnalytics': installationAnalytics,
        'ecosystemClipboardSync': ecosystemClipboardSync,
        'ecosystemScreenshotSync': ecosystemScreenshotSync,
        'ecosystemAutoReconnect': ecosystemAutoReconnect,
        'pointerSpeed': pointerSpeed,
        'ecosystemCopyReceived': ecosystemCopyReceived,
      };
}
