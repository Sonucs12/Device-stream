import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/connections_controller.dart';
import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';
import 'network_setup.dart';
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
    this.inDialog = false,
    this.addressLookup = discoveryAddresses,
  });

  final ConnectionsController connections;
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
  bool _networkAvailable = false;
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
  }

  Future<void> _checkNetwork() async {
    if (!mounted || !_visible || _searching || _checkingNetwork) return;
    final generation = _visibilityGeneration;
    _checkingNetwork = true;
    try {
      final available = (await widget.addressLookup()).isNotEmpty;
      if (!mounted || !_visible || generation != _visibilityGeneration || _searching) return;
      if (!available) {
        if (_networkAvailable || _state != DiscoveryState.noNetwork) {
          setState(() {
            _networkAvailable = false;
            _state = DiscoveryState.noNetwork;
            _devices = const [];
          });
        }
      } else if (_state == DiscoveryState.noNetwork) {
        // One bounded automatic scan when a usable network becomes available.
        _scan();
      } else if (!_networkAvailable) {
        setState(() => _networkAvailable = true);
      }
    } catch (_) {
      if (mounted && _visible && generation == _visibilityGeneration && !_searching) {
        setState(() => _networkAvailable = false);
      }
    } finally {
      _checkingNetwork = false;
    }
  }

  void _scan() {
    if (!_visible || !mounted) return;
    _finder?.stop();
    setState(() {
      _devices = const [];
      _networkAvailable = false;
      _state = DiscoveryState.checking;
    });
    late final DeviceFinder finder;
    finder = DeviceFinder(
      (found) {
        if (mounted && _visible && identical(_finder, finder)) {
          setState(() => _devices = found);
        }
      },
      addressLookup: () async {
        final addresses = await widget.addressLookup();
        if (mounted && _visible && identical(_finder, finder)) {
          _networkAvailable = addresses.isNotEmpty;
        }
        return addresses;
      },
      onState: (state) {
        if (mounted && _visible && identical(_finder, finder)) {
          setState(() {
            _state = state;
            if (state == DiscoveryState.noNetwork) {
              _networkAvailable = false;
              _devices = const [];
            }
          });
          if (!_searching) unawaited(_checkNetwork());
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
    final searching = _searching;
    final canRetry = nearbyCanRetry(_state, _networkAvailable);
    final content = ListenableBuilder(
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
            const Text('Connect to Wi-Fi, a hotspot or Bluetooth tethering.')
          else if (_state == DiscoveryState.failed)
            const Text('Could not search for devices. Check your connection.')
          else if (_devices.isEmpty)
            const Text('No nearby devices found. Start sharing on the other device.'),
          for (final device in _devices) _tile(device),
          if (_state == DiscoveryState.noNetwork && Platform.isAndroid && !widget.inDialog)
            Align(alignment: Alignment.centerRight, child: TextButton(
              onPressed: () => openPairingSettings(context), child: const Text('Connection settings'),
            )),
          if (canRetry && !widget.inDialog)
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _scan,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Search again'),
              ),
            ),
        ],
      ),
    );
    if (!widget.inDialog) return content;
    return AlertDialog(
      scrollable: true,
      title: const DialogHeading(icon: LucideIcons.radar, title: 'Nearby devices'),
      content: SizedBox(width: 320, child: content),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (_state == DiscoveryState.noNetwork && Platform.isAndroid)
          TextButton(onPressed: () => openPairingSettings(context), child: const Text('Connection settings')),
        if (canRetry)
          TextButton.icon(
            onPressed: _scan,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Search again'),
          ),
      ],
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

/// A retry is useful only after a search finishes on a usable local network.
bool nearbyCanRetry(DiscoveryState state, bool networkAvailable) =>
    networkAvailable &&
    (state == DiscoveryState.complete || state == DiscoveryState.failed);
