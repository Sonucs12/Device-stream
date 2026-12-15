import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../controllers/connections_controller.dart';
import '../controllers/ecosystem_controller.dart';
import '../controllers/host_controller.dart';
import '../controllers/settings_controller.dart';
import '../controllers/transfer_controller.dart';
import '../controllers/update_controller.dart';
import '../services/android_bridge.dart';
import 'screens/connect_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/ecosystem_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/share_screen.dart';
import 'screens/transfers_screen.dart';
import 'widgets/messages.dart';
import 'widgets/dialog_details.dart';
import 'widgets/side_bar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.host,
    required this.transfers,
    required this.settings,
    required this.updates,
    required this.connections,
    required this.ecosystem,
  });

  final HostController host;
  final TransferController transfers;
  final SettingsController settings;
  final UpdateController updates;
  final ConnectionsController connections;
  final EcosystemController ecosystem;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

const List<Destination> _destinations = [
  (icon: Icons.home, label: 'Home'),
  (icon: Icons.wifi_tethering, label: 'Share'),
  (icon: Icons.live_tv, label: 'Watch'),
  (icon: Icons.download, label: 'Transfers'),
  (icon: Icons.settings, label: 'Settings'),
  (icon: Icons.devices, label: 'Ecosystem'),
];

class _HomeScreenState extends State<HomeScreen> with RestorationMixin {
  final _selectedTab = RestorableInt(0);
  int get _index => _selectedTab.value;

  @override
  String get restorationId => 'home_tabs';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_selectedTab, 'selected_tab');
    _watchActive.value = _index == 2;
  }
  final _watchActive = ValueNotifier(false);

  // Keeps page state when the window is resized between the two layouts.
  final _stack = GlobalKey();

  // Built once, so switching tabs does not rebuild or reset the pages.
  late final List<Widget> _pages = [
    DashboardScreen(
      host: widget.host,
      connections: widget.connections,
      transfers: widget.transfers,
      onShare: () => _select(1),
      onWatch: () => _select(2),
    ),
    ShareScreen(host: widget.host),
    ConnectScreen(
      transfers: widget.transfers,
      settings: widget.settings,
      host: widget.host,
      connections: widget.connections,
      activeTab: _watchActive,
    ),
    TransfersScreen(
      transfers: widget.transfers,
      host: widget.host,
      settings: widget.settings,
      connections: widget.connections,
      onShowCode: () => _select(1),
      onWatch: () => _select(2),
    ),
    SettingsScreen(settings: widget.settings, updates: widget.updates),
    EcosystemScreen(controller: widget.ecosystem),
  ];

  void _select(int index) {
    _watchActive.value = index == 2;
    setState(() => _selectedTab.value = index);
  }

  @override
  void initState() {
    super.initState();
    widget.host.pairRequest.addListener(_onPairRequest);
    widget.host.addListener(_onHostChange);
    widget.connections.onEvent = _toast;
    widget.connections.onPermissionChanged = _onPermissionChanged;
    widget.host.onEvent = _toast;
    widget.transfers.onEvent = _toast;
  }

  int _noticeId = 0;

  void _toast(String message, {bool error = false}) {
    if (mounted) showMessage(context, message, error: error);
  }

  /// Only permission changes need a system alert; ordinary connection events
  /// remain in-app messages.
  void _onPermissionChanged(String message, {bool error = false}) {
    _toast(message, error: error);
    AndroidBridge.notify(10 + _noticeId++ % 10, 'DeviceStream', message);
  }

  String? _hostError;

  void _onHostChange() {
    final error = widget.host.error;
    if (error != null && error != _hostError) {
      showMessage(context, error, error: true);
    }
    _hostError = error;
  }

  @override
  void dispose() {
    widget.host.pairRequest.removeListener(_onPairRequest);
    widget.host.removeListener(_onHostChange);
    widget.connections.onEvent = null;
    widget.connections.onPermissionChanged = null;
    widget.host.onEvent = null;
    widget.transfers.onEvent = null;
    _watchActive.dispose();
    _selectedTab.dispose();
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
        scrollable: true,
        title: const DialogHeading(
          icon: LucideIcons.shieldCheck,
          title: 'Allow this device?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              spacing: 12,
              children: [
                Icon(
                  Icons.devices_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 28,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Text('Wants to view and download your shared files.'),
                    ],
                  ),
                ),
              ],
            ),
            const Text('Verify that both devices display the same code.'),
            VerificationCodePanel(code: widget.host.code),
          ],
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
    final pages = IndexedStack(
      key: _stack,
      index: _index,
      sizing: StackFit.expand,
      children: _pages,
    );
    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  SideBar(
                    destinations: _destinations,
                    selected: _index,
                    onSelected: _select,
                    expanded: width >= 1000,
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
