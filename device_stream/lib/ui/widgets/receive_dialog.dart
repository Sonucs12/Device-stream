import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../host/offer_receiver.dart';
import '../../models/pairing_info.dart';
import '../../services/identity_store.dart';
import '../../services/network_service.dart';

/// Shows a code to scan and closes with the share the scanner sends back.
class ReceiveDialog extends StatefulWidget {
  const ReceiveDialog({super.key});

  @override
  State<ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends State<ReceiveDialog> {
  OfferReceiver? _receiver;
  String? _code;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final addresses = await localAddresses();
      if (addresses.isEmpty) {
        if (mounted) setState(() => _error = 'Connect to Wi-Fi first.');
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
      if (mounted) Navigator.pop(context, share);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start: $e');
    }
  }

  @override
  void dispose() {
    _receiver?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    return AlertDialog(
      title: const Text('Scan with your phone'),
      content: SizedBox(
        width: 260,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            if (_error != null)
              Text(_error!)
            else if (code == null)
              const CircularProgressIndicator()
            else
              QrImageView(
                data: code,
                size: 240,
                backgroundColor: Colors.white,
              ),
            const Text(
              'On the phone: open Connect → Scan QR code.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
