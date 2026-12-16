import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../../controllers/host_controller.dart';
import '../../core/tls_identity.dart';
import '../../models/receive_info.dart';
import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';
import '../../services/identity_store.dart';
import 'nearby_list.dart';
import '../../host/session_registry.dart';
import '../../services/storage_service.dart';
import '../navigation.dart';
import 'busy_button.dart';
import 'connected_devices.dart';
import 'dialog_details.dart';
import 'dialogs.dart';
import 'file_name_text.dart';
import 'messages.dart';
import 'network_setup.dart';
import 'qr_code.dart';
import 'section_card.dart';
import 'share_drop_zone.dart';
import 'transfer_actions.dart';
import 'transfer_device_list.dart';

/// Select files locally before choosing a receiver. Selection never replaces
/// the current share merely because a file was picked or removed.
class SendFilesCard extends StatefulWidget {
  const SendFilesCard({super.key, required this.host, required this.onShowCode});
  final HostController host;
  final VoidCallback onShowCode;

  @override
  State<SendFilesCard> createState() => _SendFilesCardState();
}

class _SendFilesCardState extends State<SendFilesCard> {
  HostController get host => widget.host;
  final _selected = <String>{};
  List<String> _publicSelection = const [];
  bool _picking = false;

  Future<void> _pick() async {
    if (_picking || host.busy) return;
    setState(() => _picking = true);
    try {
      await _add(await pickFilesToSend(FileType.any));
    } catch (_) {
      if (mounted) showMessage(context, 'Could not select files.', error: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _add(List<String> paths) async {
    final files = <String>[];
    for (final path in paths) {
      if (await FileSystemEntity.type(path) == FileSystemEntityType.file) {
        files.add(p.normalize(path));
      }
    }
    if (!mounted) return;
    if (files.length != paths.length) showMessage(context, 'Only files can be sent. Folders were skipped.');
    setState(() => _selected.addAll(files));
  }

  Future<void> _sendTo(ClientSession device) async {
    final files = List<String>.of(_selected);
    if (files.isEmpty || host.busy) return;
    final message = await host.offerToConnected(device, () async => files);
    if (mounted && message.isNotEmpty) showMessage(context, message);
  }

  bool get _publicMatches => host.hasPublicSend &&
      _publicSelection.length == _selected.length &&
      _selected.containsAll(_publicSelection);

  Future<bool> _preparePublic() async {
    if (_selected.isEmpty || host.busy) return false;
    if (_publicMatches) return true;
    if (!await ensurePairingNetwork(context, allowVpn: host.settings.value.allowVpn) || !mounted) return false;
    if (host.hasLiveViewers) {
      final replace = await confirmDialog(
        context,
        title: 'Replace the current share?',
        message: 'Sending to a new device replaces the current share and disconnects its viewers. To keep a connection, choose it from Connected devices.',
        action: 'Continue',
      );
      if (!replace || !mounted) return false;
    }
    final files = List<String>.of(_selected);
    if (files.isEmpty) return false;
    await host.startFiles(() async => files, forTransfer: true);
    if (!mounted) return false;
    if (host.error != null) showMessage(context, host.error!, error: true);
    if (!host.hasPublicSend || host.error != null) return false;
    _publicSelection = files;
    return true;
  }

  Future<void> _nearby() async {
    if (_selected.isEmpty || host.busy) return;
    if (!await ensurePairingNetwork(context, allowVpn: host.settings.value.allowVpn) || !mounted) return;
    final identity = await IdentityStore.instance.load();
    if (!mounted) return;
    final target = await showDialog<Object>(context: context, builder: (dialogContext) =>
      ListenableBuilder(listenable: host.devices, builder: (context, _) {
        final connected = host.devices.value.where((d) => d.isActive && !d.revoked).toList();
        return NearbyList(
          inDialog: true, port: receiverDiscoveryPort,
          emptyMessage: 'Open Transfers on the receiving device. Nearby devices appear automatically.',
          connectedDevices: connected.isEmpty ? null : TransferDeviceList(children: [
            for (final session in connected) TransferDeviceRow(
              key: ValueKey(session.token), name: session.name,
              status: host.canDownload(session) ? 'Connected' : 'Downloads disabled',
              onTap: host.canDownload(session) ? () => Navigator.pop(dialogContext, session) : null,
            ),
          ]),
          excludeDevice: (device) => connected.any((session) =>
            session.address == device.address && session.name == device.name),
          onSelected: (device) => Navigator.pop(dialogContext, device),
        );
      }),
    );
    if (!mounted || target == null) return;
    if (target is ClientSession) {
      if (target.isActive && !target.revoked && host.canDownload(target)) await _sendTo(target);
      else showMessage(context, 'Device is no longer available.', error: true);
      return;
    }
    if (target is! NearbyDevice) return;
    final device = target;
    final verified = await confirmDialog(context,
      title: 'Send files to ${device.name}?',
      message: 'Match the receiver code: ${verificationCode(device.fingerprint)}. Your sender code is ${verificationCode(identity.fingerprint)}.',
      action: 'Send',
    );
    if (!verified || !mounted || !await _preparePublic() || !mounted) return;
    final receiver = ReceiveInfo(hosts: [device.address], port: device.port,
      key: '', fingerprint: device.fingerprint);
    final message = await host.sendTo(receiver, nearby: true);
    if (mounted) showMessage(context, message);
  }

  Future<void> _qr() async {
    if (await _preparePublic() && mounted) await _showSendCode(context);
  }

  Future<void> _scan() async {
    if (await _preparePublic() && mounted) await scanAndSend(context, host);
  }

  Future<void> _showSendCode(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.hasPublicSend ? host.pairing : null;
        return AlertDialog(
          scrollable: true,
          title: const DialogHeading(title: 'Send files · Sender QR'),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (pairing == null)
                  const Text('Sending has stopped.')
                else ...[
                  const Text('On the receiving phone, open Transfers → Receive files → Scan to receive.', textAlign: TextAlign.center),
                  QrCode(pairing.encode()),
                  const Text('On Windows, use Nearby on the receiving device instead.', textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
          actions: [
            if (pairing != null)
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: pairing.encode()));
                  if (context.mounted) showMessage(context, 'Sender link copied.');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy link'),
              ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([host, host.devices]),
    builder: (context, _) {
      final connected = host.devices.value.where((d) => d.isActive && !d.revoked).toList();
      final enabled = !_picking && !host.busy;
      return SectionCard(
        icon: LucideIcons.send,
        title: 'Send files',
        children: [
          if (_selected.isEmpty)
            ShareDropZone(
              enabled: enabled,
              onFiles: _pick,
              onDrop: Platform.isWindows ? _add : null,
            )
          else ...[
            SelectedSendFiles(
              paths: _selected.toList(),
              enabled: enabled,
              onAdd: _pick,
              onDrop: Platform.isWindows ? _add : null,
              onRemove: (path) => setState(() => _selected.remove(path)),
            ),
            if (connected.isNotEmpty)
              TransferDeviceList(
                children: [
                  for (final device in connected)
                    TransferDeviceRow(
                      key: ValueKey(device.token),
                      name: device.name,
                      status: !host.canDownload(device) ? 'Downloads disabled' : device.transferItems.isNotEmpty ? 'Files available' : 'Connected',
                      onTap: enabled && host.canDownload(device) ? () => _sendTo(device) : null,
                    ),
                ],
              ),
            TransferActionGrid(
              minColumnWidth: Platform.isAndroid ? 116 : 176,
              children: [
                TransferOutlineButton(label: 'Show sender QR', icon: LucideIcons.qrCode, onPressed: enabled ? _qr : null),
                TransferOutlineButton(label: 'Nearby', icon: LucideIcons.radar, onPressed: enabled ? _nearby : null),
                if (Platform.isAndroid)
                  TransferOutlineButton(label: 'Scan to send', icon: LucideIcons.scanLine, onPressed: enabled ? _scan : null),
              ],
            ),
          ],
          if (host.isSending)
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                BusyButton(kind: ButtonKind.outlined, label: 'Stop sending', busyLabel: 'Stopping…', icon: Icons.stop, onPressed: host.busy ? null : host.stopSending),
                IconButton.outlined(tooltip: 'Manage connected devices', onPressed: widget.onShowCode, icon: const Icon(Icons.devices_other)),
                ShareDownloadSwitch(host: host, iconOnly: true),
              ],
            ),
        ],
      );
    },
  );
}

/// Compact file-only selection, with the same one-line filename treatment as
/// incoming files. Removing a draft file never deletes it from storage.
class SelectedSendFiles extends StatelessWidget {
  const SelectedSendFiles({super.key, required this.paths, required this.enabled, required this.onAdd, required this.onRemove, this.onDrop});
  final List<String> paths;
  final bool enabled;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  final Future<void> Function(List<String>)? onDrop;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final list = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.builder(
              shrinkWrap: true,
              primary: false,
              itemCount: paths.length,
              itemBuilder: (context, index) {
                final path = paths[index];
                return ListTile(
                  key: ValueKey(path),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: const VisualDensity(vertical: -2),
                  leading: Icon(Icons.check_circle, color: colors.primary),
                  title: FileNameText(p.basename(path)),
                  trailing: IconButton(
                    tooltip: 'Remove file',
                    onPressed: enabled ? () => onRemove(path) : null,
                    icon: const Icon(Icons.delete_outline),
                  ),
                );
              },
            ),
          ),
          Center(child: IconButton(
            tooltip: 'Add files',
            onPressed: enabled ? onAdd : null,
            icon: Icon(Icons.add, color: colors.primary),
          )),
        ],
      ),
    );
    final drop = onDrop;
    if (drop == null) return list;
    // Keep the compact selection UI. Dropping adds to the draft only; the
    // parent validates regular files and deduplicates the normalized paths.
    return DropTarget(
      onDragDone: (details) async {
        if (!enabled) return;
        final dropped = details.files.map((file) => file.path)
            .where((path) => path.isNotEmpty).toSet().toList();
        if (dropped.isNotEmpty) await drop(dropped);
      },
      child: list,
    );
  }
}
