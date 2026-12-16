import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/connections_controller.dart';
import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';
import '../../services/identity_store.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';
import 'busy_button.dart';
import 'online_dot.dart';
import 'edge_scroll_area.dart';

/// The same Nearby dialog for both file transfers and Ecosystem. The discovery
/// port determines which service is visible; file sessions are optional.
Future<NearbyDevice?> showNearbyDialog(
  BuildContext context, {
  ConnectionsController? connections,
  int port = discoveryPort,
  String emptyMessage = 'Start sharing on the other device. Nearby devices appear automatically.',
  Future<List<String>> Function() addressLookup = discoveryAddresses,
}) => showDialog<NearbyDevice>(
  context: context,
  builder: (dialogContext) => NearbyList(
    connections: connections,
    port: port,
    emptyMessage: emptyMessage,
    addressLookup: addressLookup,
    inDialog: true,
    onSelected: (device) => Navigator.pop(dialogContext, device),
  ),
);

/// One shared discovery list for Watch, Receive files and Ecosystem. Hidden routes,
/// inactive tabs and backgrounded apps never continue broadcasting.
class NearbyList extends StatefulWidget {
  const NearbyList({
    super.key,
    this.connections,
    required this.onSelected,
    this.connecting,
    this.activeTab,
    this.inDialog = false,
    this.addressLookup = discoveryAddresses,
    this.port = discoveryPort,
    this.emptyMessage = 'Start sharing on the other device. Nearby devices appear automatically.',
    this.connectedDevices,
    this.excludeDevice,
  });

  final ConnectionsController? connections;
  final Widget? connectedDevices;
  final bool Function(NearbyDevice)? excludeDevice;
  final int port;
  final String emptyMessage;
  final String? connecting;
  final void Function(NearbyDevice device) onSelected;
  final ValueNotifier<bool>? activeTab;
  final bool inDialog;
  final Future<List<String>> Function() addressLookup;

  @override
  State<NearbyList> createState() => _NearbyListState();
}

class _NearbyListState extends State<NearbyList> with WidgetsBindingObserver {
  List<NearbyDevice> _devices = const [];
  DiscoveryState _state = DiscoveryState.checking;
  DeviceFinder? _finder;
  bool _foreground = true;
  bool _routeCurrent = false;
  bool _visible = false;
  String _networkKey = '';
  int _idleChecks = 0;
  bool _quietScan = false;
  Timer? _networkTimer;
  bool _checkingNetwork = false;
  int _visibilityGeneration = 0;

  bool get _searching => _state == DiscoveryState.checking ||
      _state == DiscoveryState.searching;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    widget.activeTab?.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _sync();
  }

  @override
  void didUpdateWidget(covariant NearbyList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab) {
      oldWidget.activeTab?.removeListener(_sync);
      widget.activeTab?.addListener(_sync);
    }
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    final visible = _foreground && _routeCurrent && (widget.activeTab?.value ?? true);
    if (_visible == visible) return;
    _visible = visible;
    _visibilityGeneration++;
    if (!visible) {
      _networkTimer?.cancel();
      _networkTimer = null;
      _finder?.stop();
      _finder = null;
      return;
    }
    // Do not call setState from a route/dependency build notification.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visible && _finder == null) {
        _scan();
        // Inspect local interfaces only; this sends no discovery packets.
        _networkTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
          unawaited(_checkNetwork());
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  static String _key(List<String> addresses) =>
      (addresses.toSet().toList()..sort()).join(',');

  Future<void> _checkNetwork() async {
    if (!mounted || !_visible || _searching || _checkingNetwork) return;
    final generation = _visibilityGeneration;
    _checkingNetwork = true;
    try {
      final key = _key(await widget.addressLookup());
      if (!mounted || !_visible || generation != _visibilityGeneration || _searching) return;
      if (key.isEmpty) {
        _networkKey = '';
        _idleChecks = 0;
        if (_state != DiscoveryState.noNetwork) {
          setState(() {
            _state = DiscoveryState.noNetwork;
            _devices = const [];
          });
        }
        return;
      }
      // Start immediately after a network change; otherwise use quiet
      // refresh rounds so a host that starts sharing later appears itself.
      if (key != _networkKey || _state == DiscoveryState.noNetwork) {
        _scan();
      } else if (++_idleChecks >= 2) {
        _scan(quiet: true);
      }
    } catch (_) {
      // Retry the local interface check on the next foreground tick.
    } finally {
      _checkingNetwork = false;
    }
  }

  void _scan({bool quiet = false}) {
    if (!_visible || !mounted) return;
    _finder?.stop();
    _idleChecks = 0;
    _quietScan = quiet;
    setState(() {
      if (!quiet) _devices = const [];
      _state = DiscoveryState.checking;
    });
    var foundThisRound = <NearbyDevice>[];
    late final DeviceFinder finder;
    finder = DeviceFinder(
      (found) {
        if (mounted && _visible && identical(_finder, finder)) {
          foundThisRound = found;
          // Keep the old list until the refresh finishes, avoiding flicker.
          setState(() {
            _devices = quiet ? {..._devices, ...found}.toList() : found;
          });
        }
      },
      port: widget.port,
      addressLookup: () async {
        final addresses = await widget.addressLookup();
        if (mounted && _visible && identical(_finder, finder)) {
          _networkKey = _key(addresses);
        }
        return addresses;
      },
      onState: (state) {
        if (mounted && _visible && identical(_finder, finder)) {
          setState(() {
            _state = state;
            if (state == DiscoveryState.noNetwork) {
              _networkKey = '';
              _devices = const [];
            } else if (state == DiscoveryState.complete) {
              _devices = foundThisRound;
            }
          });
        }
      },
    );
    _finder = finder;
    unawaited(finder.start());
  }

  @override
  void dispose() {
    widget.activeTab?.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    _networkTimer?.cancel();
    _finder?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final byFingerprint = <String, NearbyDevice>{};
    for (final device in _devices) {
      if (IdentityStore.instance.isOwnFingerprint(device.fingerprint) ||
          widget.excludeDevice?.call(device) == true) continue;
      final existing = widget.connections?.find(device.fingerprint);
      if (!byFingerprint.containsKey(device.fingerprint) || existing?.client.host == device.address) {
        byFingerprint[device.fingerprint] = device;
      }
    }
    final visibleDevices = byFingerprint.values;
    final searching = _searching && !_quietScan && visibleDevices.isEmpty;
    Widget buildContent() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (widget.connectedDevices != null) widget.connectedDevices!,
          if (searching)
            const Row(
              spacing: 12,
              children: [
                SizedBox.square(dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2)),
                Expanded(child: Text('Searching for devices…')),
              ],
            )
          else if (_state == DiscoveryState.noNetwork)
            const Text('Connect to Wi-Fi, a hotspot or Bluetooth tethering.')
          else if (_state == DiscoveryState.failed)
            const Text('Could not search for devices. Check your connection.')
          else if (visibleDevices.isEmpty)
            Text(widget.emptyMessage),
          for (final device in visibleDevices) _tile(device),
        ],
      );
    final connections = widget.connections;
    final content = connections == null ? buildContent() : ListenableBuilder(
      listenable: connections,
      builder: (context, _) => buildContent(),
    );
    if (!widget.inDialog) return content;
    return AlertDialog(
      title: const DialogHeading(icon: LucideIcons.radar, title: 'Nearby devices'),
      contentPadding: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      content: SizedBox(width: 368, child: EdgeScrollArea(
        builder: (context, controller) => SingleChildScrollView(
          controller: controller, primary: false,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: content,
          ),
        ),
      )),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _tile(NearbyDevice device) {
    final connected = widget.connections?.find(device.fingerprint)?.online == true;
    return ListTile(
      mouseCursor: SystemMouseCursors.click,
      leading: const Icon(Icons.devices),
      title: Text(device.name),
      subtitle: connected
          ? const OnlineDot(online: true, label: 'Connected · Open files')
          : null,
      trailing: widget.connecting == device.fingerprint
          ? const LoadingSpinner()
          : const Icon(Icons.chevron_right),
      onTap: () => widget.onSelected(device),
    );
  }
}

