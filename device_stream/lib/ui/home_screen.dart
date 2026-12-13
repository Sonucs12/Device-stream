import 'package:flutter/material.dart';

import '../controllers/host_controller.dart';
import '../controllers/transfer_controller.dart';
import 'screens/connect_screen.dart';
import 'screens/share_screen.dart';
import 'screens/transfers_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.host, required this.transfers});

  final HostController host;
  final TransferController transfers;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  // Built once, so switching tabs does not rebuild or reset the pages.
  late final _pages = [
    ShareScreen(host: widget.host),
    ConnectScreen(transfers: widget.transfers),
    TransfersScreen(transfers: widget.transfers),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: _index, children: _pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wifi_tethering), label: 'Share'),
          NavigationDestination(icon: Icon(Icons.devices), label: 'Connect'),
          NavigationDestination(icon: Icon(Icons.download), label: 'Transfers'),
        ],
      ),
    );
  }
}
