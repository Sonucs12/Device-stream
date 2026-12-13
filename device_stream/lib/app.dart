import 'package:flutter/material.dart';

import 'controllers/host_controller.dart';
import 'controllers/transfer_controller.dart';
import 'ui/home_screen.dart';

/// Owns the controllers that must outlive individual screens.
class DeviceStreamApp extends StatefulWidget {
  const DeviceStreamApp({super.key});

  @override
  State<DeviceStreamApp> createState() => _DeviceStreamAppState();
}

class _DeviceStreamAppState extends State<DeviceStreamApp> {
  final _host = HostController();
  final _transfers = TransferController();

  @override
  void dispose() {
    _host.dispose();
    _transfers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DeviceStream',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      home: HomeScreen(host: _host, transfers: _transfers),
    );
  }
}
