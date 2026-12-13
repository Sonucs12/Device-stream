import 'package:flutter/material.dart';

import '../controllers/host_controller.dart';
import '../controllers/settings_controller.dart';
import '../controllers/transfer_controller.dart';
import '../controllers/update_controller.dart';
import 'screens/connect_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/share_screen.dart';
import 'screens/transfers_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.host,
    required this.transfers,
    required this.settings,
    required this.updates,
  });

  final HostController host;
  final TransferController transfers;
  final SettingsController settings;
  final UpdateController updates;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

typedef _Destination = ({IconData icon, String label});

const List<_Destination> _destinations = [
  (icon: Icons.home, label: 'Home'),
  (icon: Icons.wifi_tethering, label: 'Share'),
  (icon: Icons.live_tv, label: 'Watch'),
  (icon: Icons.download, label: 'Transfers'),
  (icon: Icons.settings, label: 'Settings'),
];

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  // Keeps page state when the window is resized between the two layouts.
  final _stack = GlobalKey();

  // Built once, so switching tabs does not rebuild or reset the pages.
  late final List<Widget> _pages = [
    DashboardScreen(
      host: widget.host,
      updates: widget.updates,
      onShare: () => _select(1),
      onWatch: () => _select(2),
    ),
    ShareScreen(host: widget.host),
    ConnectScreen(
      transfers: widget.transfers,
      settings: widget.settings,
      host: widget.host,
    ),
    TransfersScreen(transfers: widget.transfers),
    SettingsScreen(settings: widget.settings, updates: widget.updates),
  ];

  void _select(int index) => setState(() => _index = index);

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
          'your shared files.\n\nAllow only if it shows the code '
          '${widget.host.code}.',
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
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 720;
    final pages = IndexedStack(key: _stack, index: _index, children: _pages);
    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  NavigationRail(
                    extended: width >= 1000,
                    labelType: width >= 1000
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    selectedIndex: _index,
                    onDestinationSelected: _select,
                    destinations: [
                      for (final d in _destinations)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          label: Text(d.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: pages),
                ],
              )
            : pages,
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: _select,
              destinations: [
                for (final d in _destinations)
                  NavigationDestination(icon: Icon(d.icon), label: d.label),
              ],
            ),
    );
  }
}
