import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../host/offer_receiver.dart';
import '../../models/pairing_info.dart';
import '../../services/identity_store.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';
import 'network_setup.dart';

/// Shows a code to scan and closes with the share the scanner sends back.
class ReceiveDialog extends StatefulWidget {
  const ReceiveDialog({
    super.key,
    this.forFiles = false,
    this.allowVpn = false,
    this.addressLookup = localAddresses,
  });

  @pragma('vm:entry-point')
  static Route<PairingInfo> route(BuildContext context, Object? arguments) {
    final flags = arguments as List<Object?>;
    return DialogRoute<PairingInfo>(
      context: context,
      builder: (_) => ReceiveDialog(forFiles: flags[0] == true, allowVpn: flags[1] == true),
    );
  }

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
  bool _openingSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_openingSettings && _receiver == null && _noNetwork) {
      _start(waitForNetwork: true);
    }
  }

  Future<void> _start({bool waitForNetwork = false}) async {
    if (_starting || _receiver != null || !mounted) return;
    setState(() {
      _starting = true;
      _code = null;
      _error = null;
      _noNetwork = false;
    });
    try {
      final addresses = await waitForPairingAddresses(
        () => widget.addressLookup(allowVpn: widget.allowVpn),
        attempts: waitForNetwork ? 5 : 1,
        active: () => mounted,
      );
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

  Future<void> _connectionSettings() async {
    if (_openingSettings || _starting) return;
    setState(() => _openingSettings = true);
    try {
      final returned = await openPairingSettings(context);
      if (returned && mounted && _receiver == null) {
        await _start(waitForNetwork: true);
      }
    } finally {
      if (mounted) setState(() => _openingSettings = false);
    }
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
                ? 'Receive files · Receiver QR'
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
              Text(
                widget.forFiles
                    ? 'On the sending phone, select files in Transfers and choose Scan receiver QR. You will be asked to review the incoming files.'
                    : 'Ask the other device to scan this QR code.',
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
              onPressed: _openingSettings ? null : _connectionSettings,
              child: const Text('Wi-Fi settings'),
            )
          else
            FilledButton(
              onPressed: () => _start(waitForNetwork: true),
              child: const Text('Retry'),
            ),
      ],
    );
  }
}
