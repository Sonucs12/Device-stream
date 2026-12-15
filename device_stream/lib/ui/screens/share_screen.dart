import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/host_controller.dart';
import '../../services/storage_service.dart';
import '../navigation.dart';
import '../widgets/action_buttons.dart';
import '../widgets/busy_button.dart';
import '../widgets/connected_devices.dart';
import '../widgets/dialogs.dart';
import '../widgets/share_drop_zone.dart';
import '../widgets/messages.dart';
import '../widgets/outgoing_transfers.dart';
import '../widgets/page_body.dart';
import '../widgets/qr_code.dart';
import '../widgets/section_card.dart';
import '../widgets/transfer_actions.dart';

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.host});

  final HostController host;

  Future<void> _shareEverything(BuildContext context) async {
    final yes = await confirmDialog(
      context,
      title: 'Share all phone files?',
      message: 'Connected devices will be able to view and, if allowed, '
          'download every file on this phone, including private ones. They '
          'cannot change or delete anything.',
      action: 'Share all',
    );
    if (yes) await host.start(() async => phoneStorageRoot);
  }

  Future<void> _stop(BuildContext context) async {
    final active = host.devices.value.where((d) => d.isActive).length;
    if (active > 0) {
      final yes = await confirmDialog(
        context,
        title: 'Stop sharing?',
        message: active == 1
            ? '1 connected device will be disconnected.'
            : '$active connected devices will be disconnected.',
        action: 'Stop sharing',
      );
      if (!yes) return;
    }
    await host.stop();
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
                                if (host.sharedItems.isEmpty) const Text('No files selected'),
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
                      FilledButton.tonalIcon(
                        onPressed: () => _stop(context),
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop sharing'),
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
                  QrCode(pairing.encode()),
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
                          label: 'Scan to send',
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
          if (Platform.isWindows) ...[
            ShareDropZone(
              enabled: !host.busy,
              onDrop: (paths) => host.startFiles(() async => paths),
              onFiles: () => host.startFiles(() => pickFilesToSend(FileType.any)),
              onFolder: () => host.start(FilePicker.getDirectoryPath),
            ),
            OutlinedButton.icon(
              onPressed: host.busy ? null : host.connectFirst,
              icon: const Icon(Icons.devices),
              label: const Text('Connect first'),
            ),
          ] else
          TransferActionGrid(
            minColumnWidth: 1000,
            children: [
              BusyButton(
                label: 'Connect first',
                icon: Icons.devices,
                onPressed: host.busy ? null : host.connectFirst,
              ),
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
