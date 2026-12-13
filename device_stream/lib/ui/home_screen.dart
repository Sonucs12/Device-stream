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
  void initState() {
    super.initState();
    widget.host.pairRequest.addListener(_onPairRequest);
  }

  @override
  void dispose() {
    widget.host.pairRequest.removeListener(_onPairRequest);
    super.dispose();
  }

  Future<void> _onPairRequest() async {
    final request = widget.host.pairRequest.value;
    if (request == null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Allow this device?'),
        content: Text(
          '${request.name} (${request.address}) wants to view and download '
          'your shared files.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Deny'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    navigator.push(route).then((allow) => request.reply(allow ?? false));
    // Close the dialog if the request times out first.
    await request.answer;
    if (route.isActive) navigator.removeRoute(route);
  }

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
