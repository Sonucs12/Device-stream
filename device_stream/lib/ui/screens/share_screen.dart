import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../controllers/host_controller.dart';
import '../../models/receive_info.dart';
import '../widgets/action_buttons.dart';
import '../widgets/busy_button.dart';
import '../widgets/connected_devices.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import 'scan_screen.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.host});

  final HostController host;

  Future<void> _shareEverything(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Share all phone files?'),
        content: const Text(
          'Connected devices will be able to view and download every file on '
          'this phone, including private ones. They cannot change or delete '
          'anything.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Share all'),
          ),
        ],
      ),
    );
    if (yes == true) await host.start(() async => '/storage/emulated/0');
  }

  Future<void> _copy(BuildContext context, String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) showMessage(context, 'Pairing link copied.');
  }

  Future<void> _scanReceiver(BuildContext context) async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ScanScreen(
          accepts: (v) => ReceiveInfo.tryParse(v) != null,
        ),
      ),
    );
    if (value == null) return;
    final message = await host.sendTo(ReceiveInfo.tryParse(value)!);
    if (context.mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.pairing;
        return PageBody(
          title: 'Share',
          subtitle: 'Others can watch and download. They can never change or '
              'delete your files.',
          children: [
            if (pairing == null) _chooser(context) else ...[
              SectionCard(
                icon: Icons.folder_shared,
                title: 'Sharing now',
                children: [
                  Text(host.folder ?? ''),
                  ActionButtons(
                    children: [
                      BusyButton(
                        kind: ButtonKind.tonal,
                        label: 'Stop sharing',
                        busyLabel: 'Stopping…',
                        icon: Icons.stop,
                        onPressed: host.stop,
                      ),
                    ],
                  ),
                ],
              ),
              ConnectedDevices(host: host),
              SectionCard(
                icon: Icons.qr_code,
                title: 'Invite a device',
                children: [
                  Center(
                    child: QrImageView(
                      data: pairing.encode(),
                      size: 220,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const Text(
                    'Anyone with this code or link can view the shared files. '
                    'Removing a device replaces the code.',
                    textAlign: TextAlign.center,
                  ),
                  ActionButtons(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _copy(context, pairing.encode()),
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy link'),
                      ),
                      if (Platform.isAndroid)
                        BusyButton(
                          kind: ButtonKind.outlined,
                          label: 'Scan laptop QR code',
                          busyLabel: 'Connecting…',
                          icon: Icons.qr_code_scanner,
                          onPressed: () => _scanReceiver(context),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _chooser(BuildContext context) => SectionCard(
        icon: Icons.folder_open,
        title: 'Choose what to share',
        children: [
          ActionButtons(
            children: [
              BusyButton(
                label: 'Choose a folder',
                busyLabel: 'Starting…',
                icon: Icons.folder,
                onPressed: host.busy
                    ? null
                    : () => host.start(FilePicker.getDirectoryPath),
              ),
              // Android's folder picker does not allow the storage root.
              if (Platform.isAndroid)
                BusyButton(
                  kind: ButtonKind.outlined,
                  label: 'Share all phone files',
                  busyLabel: 'Starting…',
                  icon: Icons.phone_android,
                  onPressed:
                      host.busy ? null : () => _shareEverything(context),
                ),
            ],
          ),
        ],
      );
}
