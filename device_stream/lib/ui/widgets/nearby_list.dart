import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/connections_controller.dart';
import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';
import 'busy_button.dart';
import 'online_dot.dart';

/// One shared discovery list for Watch and Receive files. Hidden routes,
/// inactive tabs and backgrounded apps never continue broadcasting.
class NearbyList extends StatefulWidget {
  const NearbyList({
    super.key,
    required this.connections,
    required this.onSelected,
    this.connecting,
    this.activeTab,
  });

  final ConnectionsController connections;
  final String? connecting;
  final void Function(NearbyDevice device) onSelected;
  final ValueNotifier<bool>? activeTab;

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
    if (!visible) {
      _finder?.stop();
      _finder = null;
      return;
    }
    // Do not call setState from a route/dependency build notification.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visible && _finder == null) _scan();
    });
  }

  void _scan() {
    if (!_visible || !mounted) return;
    _finder?.stop();
    setState(() {
      _devices = const [];
      _state = DiscoveryState.checking;
    });
    late final DeviceFinder finder;
    finder = DeviceFinder(
      (found) {
        if (mounted && _visible && identical(_finder, finder)) {
          setState(() => _devices = found);
        }
      },
      onState: (state) {
        if (mounted && _visible && identical(_finder, finder)) {
          setState(() {
            _state = state;
            if (state == DiscoveryState.noNetwork) _devices = const [];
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
    _finder?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searching = _state == DiscoveryState.checking ||
        _state == DiscoveryState.searching;
    return ListenableBuilder(
      listenable: widget.connections,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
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
            const Text('Connect to Wi-Fi, a hotspot or Bluetooth tethering, then retry.')
          else if (_state == DiscoveryState.failed)
            const Text('Could not search for devices. Check your connection.')
          else if (_devices.isEmpty)
            const Text('No nearby devices found. Start sharing on the other device.'),
          for (final device in _devices) _tile(device),
          if (!searching)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _scan,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Search again'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(NearbyDevice device) {
    final connected = widget.connections.find(device.fingerprint) != null;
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
