import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../controllers/host_controller.dart';
import '../../services/storage_service.dart';
import '../scan_receiver.dart';
import '../widgets/action_buttons.dart';
import '../widgets/busy_button.dart';
import '../widgets/connected_devices.dart';
import '../widgets/messages.dart';
import '../widgets/outgoing_transfers.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/transfer_actions.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.host});

  final HostController host;

  Future<void> _shareEverything(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Share all phone files?'),
        content: const Text(
          'Connected devices will be able to view and, if allowed, download every file on '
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.pairing;
        return PageBody(
          title: 'Share',
          subtitle: 'Others can watch and, if allowed, download. They can never change or '
              'delete your files.',
          children: [
            if (pairing == null) _chooser(context) else ...[
              SectionCard(
                icon: Icons.folder_shared,
                title: 'Sharing now',
                children: [
                  ValueListenableBuilder(
                    valueListenable: host.devices,
                    builder: (context, devices, _) {
                      final active = devices.where((d) => d.isActive && !d.revoked).toList();
                      final custom = active.where((d) => d.sharedItems != null);
                      final showDefault = active.isEmpty || active.any((d) => d.sharedItems == null);
                      final label = Theme.of(context).textTheme.labelLarge;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          if (showDefault)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Text('Default share', style: label),
                                for (final item in host.sharedItems) Text(item),
                              ],
                            ),
                          for (final device in custom)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Text(device.name, style: label),
                                for (final item in host.deviceSharedItems(device)) Text(item),
                              ],
                            ),
                          for (final device in active.where((d) => d.transferItems.isNotEmpty))
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Text('Sending to ${device.name}', style: label),
                                for (final item in device.transferItems) Text(item),
                              ],
                            ),
                          if (!showDefault)
                            Text('New devices still receive the default share.',
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      );
                    },
                  ),
                  OutgoingTransfers(host: host, embedded: true),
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
                          onPressed: () => scanAndSend(context, host),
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
          TransferActionGrid(
            minColumnWidth: Platform.isWindows ? 190 : 1000,
            children: [
              BusyButton(
                label: 'Choose a folder',
                busyLabel: 'Starting…',
                icon: Icons.folder,
                onPressed: host.busy
                    ? null
                    : () => host.start(FilePicker.getDirectoryPath),
              ),
              BusyButton(
                kind: ButtonKind.outlined,
                label: 'Choose files',
                busyLabel: 'Starting…',
                icon: Icons.insert_drive_file_outlined,
                onPressed: host.busy
                    ? null
                    : () => host.startFiles(() => pickFilesToSend(FileType.any)),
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
