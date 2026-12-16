import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/host_controller.dart';
import '../../core/tls_identity.dart';
import '../../models/nearby_device.dart';
import '../../models/receive_info.dart';
import '../../services/discovery_service.dart';
import '../widgets/dialog_details.dart';
import '../widgets/nearby_list.dart';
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

class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.host, this.activeTab});
  final ValueNotifier<bool>? activeTab;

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
                  OutgoingTransfers(host: host, embedded: true, activeTab: activeTab),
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
              ConnectedDevices(host: host,
                nearby: !host.hasPublicSend && host.sharedItems.isNotEmpty
                    ? _NearbyViewers(host: host, activeTab: activeTab) : null,
              ),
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
          ShareDropZone(
            enabled: !host.busy,
            onDrop: Platform.isWindows
                ? (paths) => host.startFiles(() async => paths)
                : null,
            onFiles: () => host.startFiles(() => pickFilesToSend(FileType.any)),
            onFolder: () => host.start(FilePicker.getDirectoryPath),
            // Android's folder picker does not allow the storage root.
            onAll: Platform.isAndroid ? () => _shareEverything(context) : null,
          ),
        ],
      );
}

class _NearbyViewers extends StatefulWidget {
  const _NearbyViewers({required this.host, this.activeTab});
  final HostController host;
  final ValueNotifier<bool>? activeTab;

  @override
  State<_NearbyViewers> createState() => _NearbyViewersState();
}

class _NearbyViewersState extends State<_NearbyViewers> {
  String? _inviting;

  Future<void> _invite(NearbyDevice device) async {
    final host = widget.host;
    final share = host.pairing;
    if (_inviting != null || share == null || host.hasPublicSend ||
        host.sharedItems.isEmpty || host.busy) return;
    setState(() => _inviting = device.fingerprint);
    try {
      final target = ReceiveInfo(hosts: [device.address], port: device.port,
        key: '', fingerprint: device.fingerprint);
      final message = await withPairingVerification(context,
        deviceName: device.name, code: verificationCode(share.fingerprint),
        connect: () => host.sendTo(target, nearby: true),
      );
      if (mounted) showMessage(context, message);
    } finally {
      if (mounted) setState(() => _inviting = null);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      const Divider(height: 16),
      Text('Nearby devices', style: Theme.of(context).textTheme.titleSmall),
      NearbyList(
        activeTab: widget.activeTab, port: watchInvitationPort,
        connecting: _inviting,
        emptyMessage: 'Open Watch on the other device to connect.',
        excludeDevice: (device) => widget.host.devices.value.any((session) =>
          !session.revoked && session.isActive &&
          session.address == device.address && session.name == device.name),
        onSelected: _invite,
      ),
    ],
  );
}
