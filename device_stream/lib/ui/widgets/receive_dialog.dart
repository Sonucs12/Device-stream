import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../host/offer_receiver.dart';
import '../../models/pairing_info.dart';
import '../../services/android_bridge.dart';
import '../../services/identity_store.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';

/// Shows a code to scan and closes with the share the scanner sends back.
class ReceiveDialog extends StatefulWidget {
  const ReceiveDialog({
    super.key,
    this.forFiles = false,
    this.allowVpn = false,
    this.addressLookup = localAddresses,
  });

  final bool forFiles;
  final bool allowVpn;
  final Future<List<String>> Function({bool allowVpn}) addressLookup;

  @override
  State<ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends State<ReceiveDialog>
    with WidgetsBindingObserver {
  OfferReceiver? _receiver;
  String? _code;
  String? _error;
  bool _noNetwork = false;
  bool _starting = false;
  bool _retryOnResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _retryOnResume) {
      _retryOnResume = false;
      _start();
    }
  }

  Future<void> _start() async {
    if (_starting || _receiver != null || !mounted) return;
    setState(() {
      _starting = true;
      _code = null;
      _error = null;
      _noNetwork = false;
    });
    try {
      final addresses = await widget.addressLookup(allowVpn: widget.allowVpn);
      if (!mounted) return;
      if (addresses.isEmpty) {
        setState(() {
          _noNetwork = true;
          _error = 'Connect both devices to the same Wi-Fi network or hotspot.';
        });
        return;
      }
      final receiver = await OfferReceiver.start(
        await IdentityStore.instance.load(),
      );
      if (!mounted) {
        await receiver.stop();
        return;
      }
      _receiver = receiver;
      setState(() => _code = receiver.info(addresses).encode());
      final PairingInfo share = await receiver.offer;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, share);
      }
    } catch (_) {
      final receiver = _receiver;
      _receiver = null;
      await receiver?.stop();
      if (mounted) {
        setState(() {
          _code = null;
          _error = 'Could not create the QR code. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _wifiSettings() async {
    _retryOnResume = true;
    await AndroidBridge.openSettings('wifi');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _receiver?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    final error = _error;
    return AlertDialog(
      scrollable: true,
      title: DialogHeading(
        icon: _noNetwork
            ? LucideIcons.wifiOff
            : error != null
                ? Icons.error_outline
                : LucideIcons.download,
        title: _noNetwork
            ? 'No network connection'
            : widget.forFiles
                ? 'Receive files'
                : 'Pair with a code',
      ),
      content: SizedBox(
        width: 260,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (error != null)
              Text(error, textAlign: TextAlign.start)
            else if (code == null) ...[
              const Text('Preparing QR code…', textAlign: TextAlign.start),
              const Center(child: CircularProgressIndicator()),
            ] else ...[
              const Text(
                'Ask the other device to scan this QR code.',
                textAlign: TextAlign.start,
              ),
              Center(
                child: QrImageView(
                  data: code,
                  size: 240,
                  backgroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (error != null)
          if (_noNetwork && Platform.isAndroid)
            FilledButton(
              onPressed: _wifiSettings,
              child: const Text('Wi-Fi settings'),
            )
          else
            FilledButton(
              onPressed: _start,
              child: const Text('Retry'),
            ),
      ],
    );
  }
}
