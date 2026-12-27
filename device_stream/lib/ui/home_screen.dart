import 'dart:async';

import 'package:flutter/material.dart';
import '../core/random_token.dart';

import '../controllers/connections_controller.dart';
import '../controllers/ecosystem_controller.dart';
import '../controllers/remote_control_controller.dart';
import '../controllers/host_controller.dart';
import '../controllers/settings_controller.dart';
import '../controllers/transfer_controller.dart';
import '../controllers/update_controller.dart';
import '../services/android_bridge.dart';
import '../services/shared_files.dart';
import 'widgets/dialogs.dart';
import 'widgets/options_sheet.dart';
import '../services/windows_alerts.dart';
import 'screens/connect_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/ecosystem_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/share_screen.dart';
import 'screens/transfers_screen.dart';
import 'widgets/messages.dart';
import 'widgets/dialog_details.dart';
import 'widgets/screen_share_coordinator.dart';
import 'dart:io';
import '../models/device_kind.dart';
import '../controllers/screen_share_controller.dart';
import 'widgets/side_bar.dart';
import 'widgets/scrollable_bottom_nav.dart';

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
  (icon: Icons.devices, label: 'Ecosystem'),
  (icon: Icons.settings, label: 'Settings'),
];

class _HomeScreenState extends State<HomeScreen> with RestorationMixin, WidgetsBindingObserver {
  final _selectedTab = RestorableInt(0);
  int get _index => _selectedTab.value;

  @override
  String get restorationId => 'home_tabs';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_selectedTab, 'selected_tab');
    _shareActive.value = _index == 1;
    _watchActive.value = _index == 2;
    _transfersActive.value = _index == 3;
  }
  final _shareActive = ValueNotifier(false);
  final _watchActive = ValueNotifier(false);
  final _transfersActive = ValueNotifier(false);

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
      ecosystem: widget.ecosystem,
      onEcosystem: () => _select(4),
    ),
    ShareScreen(host: widget.host, activeTab: _shareActive),
    ConnectScreen(
      transfers: widget.transfers,
      settings: widget.settings,
      host: widget.host,
      connections: widget.connections,
      activeTab: _watchActive,
    ),
    TransfersScreen(
      activeTab: _transfersActive,
      transfers: widget.transfers,
      host: widget.host,
      settings: widget.settings,
      connections: widget.connections,
      onShowCode: () => _select(1),
      onWatch: () => _select(2),
    ),
    EcosystemScreen(controller: widget.ecosystem),
    SettingsScreen(settings: widget.settings, updates: widget.updates),
  ];

  void _select(int index) {
    _shareActive.value = index == 1;
    _watchActive.value = index == 2;
    _transfersActive.value = index == 3;
    setState(() => _selectedTab.value = index);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AndroidBridge.onPairingDecision(_notificationDecision);
    SharedFiles.onAvailable(_receiveSharedFiles);
    WidgetsBinding.instance.addPostFrameCallback((_) => _receiveSharedFiles());
    widget.host.pairRequest.addListener(_onPairRequest);
    widget.ecosystem.addListener(_onEcosystemPairRequest);
    widget.host.addListener(_onHostChange);
    widget.connections.onEvent = _toast;
    widget.connections.onIncomingOffer = _incomingOffer;
    widget.connections.onIncomingShare = (message, {error = false}) {
      unawaited(WindowsAlerts.show(message, page: 'watch'));
    };
    WindowsAlerts.onOpen((page) {
      if (!mounted) return;
      if (page == 'watch') _select(2);
      if (page == 'transfers') _select(3);
    });
    widget.connections.onPermissionChanged = _onPermissionChanged;
    widget.host.onEvent = _toast;
    widget.transfers.onEvent = _toast;
  }

  bool _askingShared = false;

  /// Files shared from another app: ask where they should go, then load them there.
  Future<void> _receiveSharedFiles() async {
    if (_askingShared || !mounted) return;
    _askingShared = true;
    try {
      while (mounted) {
        final paths = await SharedFiles.take();
        if (paths == null || !mounted) break;
        final count = paths.length;
        final choice = await showOptions<String>(context,
          title: count == 1 ? 'Open this file in' : 'Open $count files in',
          headingIcon: Icons.ios_share,
          options: const [
            Option('stream', 'Stream', icon: Icons.wifi_tethering),
            Option('transfer', 'Transfer', icon: Icons.download),
          ]);
        if (choice == null || !mounted) continue;
        if (choice == 'transfer') {
          SharedFiles.transferQueue.value = [...SharedFiles.transferQueue.value, ...paths];
          _select(3);
          continue;
        }
        final host = widget.host;
        if (host.busy) {
          showMessage(context, 'Please wait, sharing is starting.', error: true);
          continue;
        }
        if (host.isSharing && host.hasLiveViewers) {
          final replace = await confirmDialog(context,
            title: 'Replace the current share?',
            message: 'Streaming these files replaces the current share and disconnects its viewers.',
            action: 'Continue');
          if (!replace || !mounted) continue;
        }
        _select(1);
        await host.startFiles(() async => paths);
        if (mounted && host.error != null) showMessage(context, host.error!, error: true);
      }
    } finally {
      _askingShared = false;
    }
  }

  void _incomingOffer(String message, {bool error = false}) {
    unawaited(WindowsAlerts.show(message, page: 'transfers'));
    // Transfers shows the acceptance dialog itself, not a duplicate toast.
    if (mounted && (!_transfersActive.value || !_foreground)) {
      showMessage(context, message, error: error);
    }
  }

  int _noticeId = 0;

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    unawaited(WindowsAlerts.show(message));
    showMessage(context, message, error: error);
  }

  /// Use system alerts only for permission changes.
  void _onPermissionChanged(String message, {bool error = false}) {
    _toast(message, error: error);
    AndroidBridge.notify(10 + _noticeId++ % 10, 'MyStream', message);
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
    WidgetsBinding.instance.removeObserver(this);
    AndroidBridge.onPairingDecision(null);
    _fileNotice.clear();
    _ecosystemNotice.clear();
    widget.host.pairRequest.removeListener(_onPairRequest);
    widget.ecosystem.removeListener(_onEcosystemPairRequest);
    widget.host.removeListener(_onHostChange);
    widget.connections.onEvent = null;
    widget.connections.onIncomingOffer = null;
    widget.connections.onIncomingShare = null;
    WindowsAlerts.onOpen(null);
    widget.connections.onPermissionChanged = null;
    widget.host.onEvent = null;
    widget.transfers.onEvent = null;
    _shareActive.dispose();
    _watchActive.dispose();
    _transfersActive.dispose();
    _selectedTab.dispose();
    super.dispose();
  }

  final _fileNotice = _PairNotice(71);
  final _ecosystemNotice = _PairNotice(72);
  bool get _foreground => WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _onPairRequest();
    _onEcosystemPairRequest();
  }

  void _notificationDecision(String token, bool allow) {
    if (!mounted) return;
    if (_fileNotice.token == token &&
        identical(_fileNotice.request, widget.host.pairRequest.value)) {
      widget.host.pairRequest.value?.reply(allow);
    } else if (_ecosystemNotice.token == token &&
        identical(_ecosystemNotice.request, widget.ecosystem.pendingApproval)) {
      widget.ecosystem.approve(allow);
    }
  }

  void _onPairRequest() {
    final request = widget.host.pairRequest.value;
    _presentPair(
      _fileNotice, request,
      name: request?.name ?? '', code: widget.host.code,
      description: 'Wants to view and download your shared files.',
      reply: (allow) { request?.reply(allow); },
    );
  }

  void _onEcosystemPairRequest() {
    final c = widget.ecosystem;
    final request = c.pendingApproval;
    _presentPair(
      _ecosystemNotice, request,
      name: c.pendingPeer ?? '', code: c.pendingCode ?? '',
      description: 'Wants to connect to Ecosystem.',
      reply: (allow) { if (identical(c.pendingApproval, request)) c.approve(allow); },
    );
  }

  void _presentPair(_PairNotice notice, Object? request, {
    required String name, required String code, required String description,
    required void Function(bool) reply,
  }) {
    if (!mounted) return;
    if (!identical(notice.request, request)) {
      notice.clear();
      notice.request = request;
      if (request != null) notice.token = randomToken();
    }
    if (request == null) return;
    if (Platform.isWindows) {
      final hidden = WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden;
      if (!hidden) notice.windowsAlerted = false;
      if (notice.route == null || (hidden && !notice.windowsAlerted)) {
        notice.windowsAlerted = hidden;
        unawaited(WindowsAlerts.show('$name: $description Open MyStream to review.', page: 'review'));
      }
    }
    if (!_foreground && AndroidBridge.supportsPairingNotifications) {
      if (!notice.notified) {
        notice.notified = true;
        unawaited(AndroidBridge.showPairingNotification(
          notice.id, notice.token!, name, code, description,
        ));
      }
      return;
    }
    if (notice.notified) {
      notice.notified = false;
      unawaited(AndroidBridge.cancelNotification(notice.id));
    }
    if (notice.route != null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<bool>(
      context: context, barrierDismissible: false,
      builder: (_) => PairingVerificationDialog(
        deviceName: name, code: code, approval: true, description: description,
      ),
    );
    notice.route = route;
    navigator.push(route).then((allow) {
      if (!identical(notice.route, route) || !identical(notice.request, request)) return;
      notice.route = null;
      if (mounted) reply(allow ?? false);
    });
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
    return ValueListenableBuilder<DeviceKind>(valueListenable: widget.ecosystem.peerKindListenable,
      child: Scaffold(
      body: SafeArea(child: Column(children: [
        if (Platform.isWindows) ValueListenableBuilder<ScreenShareState>(
          valueListenable: widget.ecosystem.screen.state,
          builder: (context, state, _) => state == ScreenShareState.sharing
            ? Material(color: Theme.of(context).colorScheme.errorContainer, child: ListTile(
                dense: true, leading: const Icon(Icons.screen_share_outlined),
                title: const Text('Sharing your screen'), trailing: TextButton(
                  onPressed: widget.ecosystem.screen.stop, child: const Text('Stop sharing'))))
            : const SizedBox.shrink(),
        ),
        ValueListenableBuilder<RemoteControlState>(
          valueListenable: widget.ecosystem.control.state,
          builder: (context, state, _) => state == RemoteControlState.controlled
            ? Material(color: Theme.of(context).colorScheme.errorContainer, child: ListTile(
                dense: true, leading: const Icon(Icons.touch_app),
                title: const Text('Your device is being controlled'), trailing: TextButton(
                  onPressed: widget.ecosystem.control.stop, child: const Text('Stop'))))
            : const SizedBox.shrink(),
        ),
        Expanded(child: wide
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
            : pages),
      ])),
      bottomNavigationBar: wide
          ? null
          : ScrollableBottomNav(
              destinations: _destinations,
              selectedIndex: _index,
              onDestinationSelected: _select,
            ),
    ), builder: (context, kind, child) => ScreenShareCoordinator(
      controller: widget.ecosystem.screen, control: widget.ecosystem.control, peerKind: kind, child: child!),
    );
  }
}

/// Bind notifications and dialogs to their original request.
class _PairNotice {
  _PairNotice(this.id);
  final int id;
  Object? request;
  String? token;
  bool notified = false;
  bool windowsAlerted = false;
  DialogRoute<bool>? route;

  void clear() {
    final previous = route;
    route = null;
    request = null;
    token = null;
    windowsAlerted = false;
    if (notified) unawaited(AndroidBridge.cancelNotification(id));
    notified = false;
    if (previous != null && previous.isActive) previous.navigator?.removeRoute(previous);
  }
}
