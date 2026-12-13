import 'dart:io';

import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/transfer_controller.dart';
import '../../models/pairing_info.dart';
import 'browser_screen.dart';
import 'scan_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.transfers});

  final TransferController transfers;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _link = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScanScreen()),
    );
    if (value == null || !mounted) return;
    _link.text = value;
    await _connect();
  }

  Future<void> _connect() async {
    if (_busy) return;
    final pairing = PairingInfo.tryParse(_link.text);
    if (pairing == null) {
      setState(() => _error = 'That is not a valid pairing link.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final client = await RemoteClient.connect(pairing);
      if (!mounted) {
        client.close();
        return;
      }
      setState(() => _busy = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BrowserScreen(
            client: client,
            transfers: widget.transfers,
          ),
        ),
      );
    } on RemoteException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            spacing: 16,
            children: [
              if (Platform.isAndroid)
                FilledButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR code'),
                ),
              TextField(
                controller: _link,
                decoration: InputDecoration(
                  labelText: 'Pairing link',
                  border: const OutlineInputBorder(),
                  errorText: _error,
                  errorMaxLines: 3,
                ),
                onSubmitted: (_) => _connect(),
              ),
              FilledButton(
                onPressed: _busy ? null : _connect,
                child: Text(_busy ? 'Connecting…' : 'Connect'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
