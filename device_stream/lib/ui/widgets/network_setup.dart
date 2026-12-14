import 'dart:io';

import 'package:flutter/material.dart';

import '../../services/android_bridge.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';
import 'messages.dart';

/// System-controlled Wi-Fi panel with Bluetooth and hotspot settings fallback.
Future<bool> openPairingSettings(BuildContext context) async {
  final page = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: DialogHeading(icon: Icons.wifi, title: 'Connect devices'),
          ),
          ListTile(
            leading: const Icon(Icons.wifi),
            title: const Text('Wi-Fi'),
            subtitle: const Text('Join the same network'),
            onTap: () => Navigator.pop(context, 'wifi'),
          ),
          ListTile(
            leading: const Icon(Icons.wifi_tethering),
            title: const Text('Hotspot & tethering'),
            subtitle: const Text('Share a local network or enable Bluetooth tethering'),
            onTap: () => Navigator.pop(context, 'tether'),
          ),
          ListTile(
            leading: const Icon(Icons.bluetooth),
            title: const Text('Bluetooth'),
            subtitle: const Text('Pair devices before using Bluetooth tethering'),
            onTap: () => Navigator.pop(context, 'bluetooth'),
          ),
        ],
      ),
    ),
  );
  if (page == null || !context.mounted) return false;
  final opened = await AndroidBridge.openConnectionSettings(page);
  if (!opened && context.mounted) {
    showMessage(context, 'Could not open connection settings.', error: true);
  }
  return opened;
}

/// Check before file selection so the original action can continue on return.
Future<bool> ensurePairingNetwork(BuildContext context, {bool allowVpn = false}) async {
  try {
    if ((await localAddresses(allowVpn: allowVpn)).isNotEmpty) return true;
  } catch (_) {
    // Offer an explicit retry.
  }
  if (!context.mounted) return false;
  return await showDialog<bool>(
    context: context,
    builder: (_) => _NetworkRequiredDialog(allowVpn: allowVpn),
  ) ?? false;
}

class _NetworkRequiredDialog extends StatefulWidget {
  const _NetworkRequiredDialog({required this.allowVpn});
  final bool allowVpn;

  @override
  State<_NetworkRequiredDialog> createState() => _NetworkRequiredDialogState();
}

class _NetworkRequiredDialogState extends State<_NetworkRequiredDialog>
    with WidgetsBindingObserver {
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (!mounted || _checking) return;
    setState(() => _checking = true);
    try {
      final addresses = await waitForPairingAddresses(
        () => localAddresses(allowVpn: widget.allowVpn),
        active: () => mounted,
      );
      if (mounted && addresses.isNotEmpty && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      // Keep the friendly instructions.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _settings() async {
    final returned = await openPairingSettings(context);
    if (returned && mounted) await _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const DialogHeading(icon: Icons.wifi_off, title: 'Connect devices'),
    content: Text(_checking
        ? 'Checking connection…'
        : 'Connect both devices to the same Wi-Fi, hotspot or Bluetooth tethering.'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
      if (Platform.isAndroid)
        TextButton(onPressed: _checking ? null : _settings, child: const Text('Connection settings')),
      FilledButton(onPressed: _checking ? null : _check, child: const Text('Retry')),
    ],
  );
}
