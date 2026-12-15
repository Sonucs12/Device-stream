import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../controllers/host_controller.dart';
import '../../host/session_registry.dart';
import '../../services/storage_service.dart';
import 'busy_button.dart';
import 'dialogs.dart';
import 'messages.dart';
import 'section_card.dart';
import 'dialog_details.dart';
import 'transfer_actions.dart';

/// The devices that can read your share, with a way to remove each one.
class ConnectedDevices extends StatefulWidget {
  const ConnectedDevices({super.key, required this.host});

  final HostController host;

  @override
  State<ConnectedDevices> createState() => _ConnectedDevicesState();
}

class _ConnectedDevicesState extends State<ConnectedDevices> {
  late final Timer _refresh;

  @override
  void initState() {
    super.initState();
    // Active and idle change with time, not with an event.
    _refresh = Timer.periodic(const Duration(seconds: 5), (_) {
      if (widget.host.devices.value.isNotEmpty) setState(() {});
    });
  }

  @override
  void dispose() {
    _refresh.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.host.devices,
      builder: (context, devices, _) => SectionCard(
        icon: Icons.devices,
        title: 'Connected devices (${devices.where((d) => d.isActive).length})',
        children: [
          if (devices.isEmpty) const Text('Waiting for a device to connect.'),
          for (final device in devices) _tile(device),
        ],
      ),
    );
  }

  Future<void> _permissions(ClientSession device) =>
      _showDownloadSettings(context, widget.host, device: device);

  Future<void> _remove(ClientSession device) async {
    final host = widget.host;
    final yes = await confirmDialog(
      context,
      title: 'Remove ${device.name}?',
      message: 'It loses access and the pairing code changes.',
      action: 'Remove',
    );
    if (yes) host.remove(device);
  }

  Widget _tile(ClientSession device) {
    final activities = [
      if (device.previews > 0) 'Viewing media',
      if (device.outgoing.isNotEmpty) 'Receiving files',
    ];
    final state = !device.isActive
        ? 'Disconnected'
        : activities.isEmpty ? 'Connected' : activities.join(' · ');
    return ListTile(
      key: ValueKey(device.token),
      mouseCursor: SystemMouseCursors.click,
      leading: Badge(
        backgroundColor: device.isActive ? Colors.green : Colors.grey,
        child: const Icon(Icons.devices_other),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      title: Text(device.name),
      subtitle: Text(state),
      onTap: () => _permissions(device),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Downloads and shared files',
            onPressed: () => _permissions(device),
            icon: const Icon(Icons.settings_outlined),
          ),
          TextButton(
            onPressed: () => _remove(device),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

/// Shared by the active Share and Send cards. Details stay in the sheet.
class ShareDownloadSwitch extends StatelessWidget {
  const ShareDownloadSwitch({super.key, required this.host, this.iconOnly = false});
  final HostController host;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) => iconOnly
      ? IconButton.outlined(
          tooltip: 'Download settings',
          onPressed: () => _showDownloadSettings(context, host),
          icon: const Icon(Icons.settings_outlined),
        )
      : OutlinedButton.icon(
          onPressed: () => _showDownloadSettings(context, host),
          icon: const Icon(Icons.settings_outlined),
          label: const Text('Download settings'),
        );
}

Future<void> _showDownloadSettings(BuildContext context, HostController host,
    {ClientSession? device}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 640),
  isScrollControlled: true,
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: ListenableBuilder(
        listenable: host,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            DialogHeading(
              icon: device == null ? Icons.settings_outlined : Icons.devices_other,
              title: device?.name ?? 'Download settings',
            ),
            SwitchListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              title: const Text('Allow downloads'),
              subtitle: Text(device == null
                  ? 'When off, devices can only view supported media.'
                  : host.allowDownloads
                      ? 'Allow this device to save shared files.'
                      : 'Downloads are disabled for the entire share.'),
              value: device == null ? host.allowDownloads : host.canDownload(device),
              onChanged: !host.isSharing || (device != null && (device.revoked || !host.allowDownloads))
                  ? null
                  : (allowed) {
                      if (device == null) {
                        host.setAllowDownloads(allowed);
                      } else {
                        host.setDeviceDownloads(device, allowed);
                      }
                    },
            ),
            if (device != null) ...[
              if (!host.allowDownloads)
                OutlinedButton(onPressed: () => host.setAllowDownloads(true), child: const Text('Enable downloads for the share')),
              const Divider(),
              Text('Shared files', style: Theme.of(context).textTheme.titleMedium),
              for (final item in host.deviceSharedItems(device))
                Text(item),
              const SizedBox(height: 6),
              TransferActionGrid(minColumnWidth: 220, children: [
              BusyButton(
                kind: ButtonKind.outlined,
                label: 'Choose another folder',
                icon: Icons.folder_open,
                onPressed: !host.isSharing || device.revoked || host.busy ? null : () async {
                  final message = await host.replaceDeviceShare(device, pickFolder: FilePicker.getDirectoryPath);
                  if (context.mounted && message != null) showMessage(context, message);
                },
              ),
              BusyButton(
                kind: ButtonKind.outlined,
                label: 'Choose other files',
                icon: Icons.file_present,
                onPressed: !host.isSharing || device.revoked || host.busy ? null : () async {
                  final message = await host.replaceDeviceShare(device, pickFiles: () => pickFilesToSend(FileType.any));
                  if (context.mounted && message != null) showMessage(context, message);
                },
              ),
              ]),
            ],
          ],
        ),
      ),
    ),
  ),
);
