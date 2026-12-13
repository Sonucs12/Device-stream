import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../controllers/host_controller.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.host});

  final HostController host;

  Future<void> _copy(BuildContext context, String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pairing link copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.pairing;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                if (pairing == null)
                  const Text(
                    'Choose a folder to share with your other devices.',
                    textAlign: TextAlign.center,
                  )
                else ...[
                  QrImageView(
                    data: pairing.encode(),
                    size: 240,
                    backgroundColor: Colors.white,
                  ),
                  Text('Sharing ${host.folder}', textAlign: TextAlign.center),
                  const Text(
                    'Scan this code on the other device, or copy the link.\n'
                    'Anyone with it can view and download this folder.',
                    textAlign: TextAlign.center,
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _copy(context, pairing.encode()),
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy link'),
                  ),
                ],
                if (host.error != null)
                  Text(
                    host.error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton.icon(
                  onPressed: host.busy
                      ? null
                      : host.isSharing
                          ? host.stop
                          : () => host.start(FilePicker.getDirectoryPath),
                  icon: Icon(host.isSharing ? Icons.stop : Icons.folder_open),
                  label: Text(
                    host.isSharing ? 'Stop sharing' : 'Choose folder',
                  ),
                ),
                // Android's folder picker does not allow the storage root.
                if (Platform.isAndroid && !host.isSharing)
                  OutlinedButton.icon(
                    onPressed: host.busy
                        ? null
                        : () => host.start(() async => '/storage/emulated/0'),
                    icon: const Icon(Icons.phone_android),
                    label: const Text('Share all phone files'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
