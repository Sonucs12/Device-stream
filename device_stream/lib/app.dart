import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'controllers/connections_controller.dart';
import 'controllers/ecosystem_controller.dart';
import 'controllers/host_controller.dart';
import 'controllers/settings_controller.dart';
import 'controllers/transfer_controller.dart';
import 'controllers/update_controller.dart';
import 'services/android_bridge.dart';
import 'services/windows_update.dart';
import 'services/velopack_update.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/smooth_scroll.dart';

/// Owns the controllers that must outlive individual screens.
class DeviceStreamApp extends StatefulWidget {
  const DeviceStreamApp({super.key});

  @override
  State<DeviceStreamApp> createState() => _DeviceStreamAppState();
}

class _DeviceStreamAppState extends State<DeviceStreamApp> {
  final _settings = SettingsController();
  late final _transfers = TransferController(_settings);
  late final _updates = UpdateController(_settings);
  final _connections = ConnectionsController();
  late final _host = HostController(_settings);
  late final _ecosystem = EcosystemController(() => _settings.value.deviceName);

  String? _service;

  /// The background service and its notification exist only while this device
  /// is sharing or downloading.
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
            ? 'DeviceStream is sharing'
            : next == 'ecosystem' ? 'DeviceStream Ecosystem' : 'DeviceStream is downloading',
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
    _host.addListener(_applyService);
    _ecosystem.addListener(_applyService);
    _transfers.addListener(_applyService);
    AndroidBridge.onInstallerStatus(_updates.onInstallerStatus);
    _updates.check(quiet: true);
    if (!isVelopackInstallation) ensureWindowsDesktopShortcut();
    _settings.load().then((_) => _applyRouting());
    _settings.addListener(_applyRouting);
  }

  bool? _preferWifi;

  // A VPN needs the normal route, so Wi-Fi is only forced without one.
  void _applyRouting() {
    // Forcing Wi-Fi would block a VPN or a Bluetooth network.
    final prefer = !_settings.value.allowVpn && !_settings.value.bluetooth;
    if (prefer == _preferWifi) return;
    _preferWifi = prefer;
    AndroidBridge.preferWifi(prefer);
  }

  @override
  void dispose() {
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
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, home) => MaterialApp(
        title: 'DeviceStream',
        restorationScopeId: 'device_stream',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const AppScrollBehavior(),
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: switch (_settings.value.theme) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        home: home,
      ),
      child: HomeScreen(
        host: _host,
        transfers: _transfers,
        settings: _settings,
        updates: _updates,
        connections: _connections,
        ecosystem: _ecosystem,
      ),
    );
  }
}
