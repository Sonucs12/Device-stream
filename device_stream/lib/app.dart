import 'package:flutter/material.dart';

import 'controllers/host_controller.dart';
import 'controllers/settings_controller.dart';
import 'controllers/transfer_controller.dart';
import 'controllers/update_controller.dart';
import 'services/android_bridge.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

/// Owns the controllers that must outlive individual screens.
class DeviceStreamApp extends StatefulWidget {
  const DeviceStreamApp({super.key});

  @override
  State<DeviceStreamApp> createState() => _DeviceStreamAppState();
}

class _DeviceStreamAppState extends State<DeviceStreamApp> {
  final _settings = SettingsController();
  final _transfers = TransferController();
  final _updates = UpdateController();
  late final _host = HostController(_settings);

  @override
  void initState() {
    super.initState();
    _updates.check(quiet: true);
    _settings.load().then((_) => _applyRouting());
    _settings.addListener(_applyRouting);
  }

  bool? _preferWifi;

  // A VPN needs the normal route, so Wi-Fi is only forced without one.
  void _applyRouting() {
    final prefer = !_settings.value.allowVpn;
    if (prefer == _preferWifi) return;
    _preferWifi = prefer;
    AndroidBridge.preferWifi(prefer);
  }

  @override
  void dispose() {
    _host.dispose();
    _transfers.dispose();
    _updates.dispose();
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, home) => MaterialApp(
        title: 'DeviceStream',
        debugShowCheckedModeBanner: false,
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
      ),
    );
  }
}
