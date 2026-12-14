import 'dart:io';

import 'package:flutter/material.dart';

import '../../services/android_bridge.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';
import 'messages.dart';

/// Open Android's own Wi-Fi panel directly. The native bridge falls back to
/// system settings when a compact panel is not available.
Future<bool> openPairingSettings(BuildContext context) async {
  final opened = await AndroidBridge.openConnectionSettings('wifi');
  if (!opened && context.mounted) {
    showMessage(context, 'Could not open Wi-Fi settings.', error: true);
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
  bool _openingSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_openingSettings) _check();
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
    if (_openingSettings || _checking) return;
    setState(() => _openingSettings = true);
    try {
      final returned = await openPairingSettings(context);
      if (returned && mounted) await _check();
    } finally {
      if (mounted) setState(() => _openingSettings = false);
    }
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
      FilledButton(
        onPressed: _checking || _openingSettings ? null : (Platform.isAndroid ? _settings : _check),
        child: Text(Platform.isAndroid ? 'Connect' : 'Retry'),
      ),
    ],
  );
}
