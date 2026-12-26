import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'controllers/connections_controller.dart';
import 'services/network_service.dart';
import 'controllers/ecosystem_controller.dart';
import 'controllers/host_controller.dart';
import 'controllers/settings_controller.dart';
import 'controllers/transfer_controller.dart';
import 'controllers/update_controller.dart';
import 'services/android_bridge.dart';
import 'services/installation_analytics.dart';
import 'services/windows_update.dart';
import 'services/velopack_update.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/smooth_scroll.dart';
import 'ui/widgets/listen_select.dart';

/// Owns the controllers that must outlive individual screens.
class DeviceStreamApp extends StatefulWidget {
  const DeviceStreamApp({super.key});

  @override
  State<DeviceStreamApp> createState() => _DeviceStreamAppState();
}

class _DeviceStreamAppState extends State<DeviceStreamApp> with WidgetsBindingObserver {
  final _settings = SettingsController();
  final _analytics = InstallationAnalytics();
  bool _settingsLoaded = false;
  bool _foreground = true;

  bool get _analyticsAllowed => mounted && _settingsLoaded && _foreground &&
      _settings.value.installationAnalytics;

  void _reportInstallation() {
    if (_analyticsAllowed) {
      unawaited(_analytics.report(allowed: () => _analyticsAllowed));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _reportInstallation();
  }
  late final _transfers = TransferController(_settings);
  late final _updates = UpdateController(_settings);
  late final _connections = ConnectionsController(
    addresses: () => localAddresses(allowVpn: _settings.value.allowVpn));
  late final _host = HostController(_settings);
  late final _ecosystem = EcosystemController(() => _settings.value.deviceName, settings: _settings);

  late final _home = HomeScreen(host: _host, transfers: _transfers,
    settings: _settings, updates: _updates, connections: _connections, ecosystem: _ecosystem);

  String? _service;

  /// Keep the background service active only during sharing or downloads.
  void _applyService() {
    final folder = _host.isSharing ? _host.folder : null;
    final next = folder != null
        ? 'share:$folder'
        : _transfers.downloading
            ? 'download'
            : _ecosystem.enabled ? 'ecosystem' : null;
    if (next == _service) return;
    _service = next;
    if (next == null) {
      AndroidBridge.stopService();
    } else {
      AndroidBridge.startService(
        title: folder != null
            ? 'MyStream is sharing'
            : next == 'ecosystem' ? 'MyStream Ecosystem' : 'MyStream is downloading',
        text: folder != null
            ? p.basename(folder)
            : next == 'ecosystem' ? 'Trusted device sync is enabled' : 'Downloads continue in the background',
        stoppable: folder != null,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _host.addListener(_applyService);
    _ecosystem.addListener(_applyService);
    _transfers.addListener(_applyService);
    AndroidBridge.onInstallerStatus(_updates.onInstallerStatus);
    if (!isVelopackInstallation) ensureWindowsDesktopShortcut();
    unawaited(_settings.load().then((_) {
      if (!mounted) return;
      _settingsLoaded = true;
      unawaited(_updates.check(quiet: true));
      _applyRouting();
      _reportInstallation();
    }));
    _settings.addListener(_applyRouting);
    _settings.addListener(_reportInstallation);
  }

  bool? _preferWifi;

  // A VPN needs the normal route, so Wi-Fi is only forced without one.
  void _applyRouting() {
    // Forcing Wi-Fi would block a VPN or a Bluetooth network.
    preferBluetoothPan = _settings.value.bluetooth;
    final prefer = !_settings.value.allowVpn && !_settings.value.bluetooth;
    if (prefer == _preferWifi) return;
    _preferWifi = prefer;
    AndroidBridge.preferWifi(prefer);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_reportInstallation);
    _settings.removeListener(_applyRouting);
    AndroidBridge.stopService();
    _ecosystem.removeListener(_applyService);
    _ecosystem.dispose();
    _host.dispose();
    _transfers.dispose();
    AndroidBridge.onInstallerStatus(null);
    _updates.dispose();
    _connections.dispose();
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenSelect<String>(
      listenable: _settings,
      select: () => _settings.value.theme,
      builder: (context, selectedTheme) => MaterialApp(
        title: 'MyStream',
        restorationScopeId: 'device_stream',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const AppScrollBehavior(),
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: switch (selectedTheme) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        home: _home,
      ),
    );
  }
}
