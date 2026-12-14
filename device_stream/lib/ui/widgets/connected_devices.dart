import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../host/session_registry.dart';
import 'section_card.dart';
import 'dialog_details.dart';
import 'setting_switch.dart';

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
        title: 'Connected devices '
            '(${devices.where((d) => d.isActive).length} of '
            '${widget.host.settings.value.maxDevices})',
        children: [
          if (devices.isEmpty) const Text('Waiting for a device to connect.'),
          for (final device in devices) _tile(device),
        ],
      ),
    );
  }

  Future<void> _permissions(ClientSession device) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: widget.host,
      builder: (context, _) => AlertDialog(
        title: DialogHeading(icon: Icons.devices_other, title: device.name),
        content: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Allow downloads'),
          subtitle: Text(widget.host.allowDownloads
              ? 'Allow this device to save shared files.'
              : 'Downloads are disabled for the entire share.'),
          value: widget.host.canDownload(device),
          onChanged: widget.host.allowDownloads && !device.revoked && widget.host.isSharing
              ? (allowed) => widget.host.setDeviceDownloads(device, allowed)
              : null,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
        ],
      ),
    ),
  );

  Widget _tile(ClientSession device) {
    final state = !device.isActive
        ? 'Disconnected'
        : device.streams > 0
            ? 'Streaming now'
            : 'Connected';
    final permission = widget.host.canDownload(device) ? 'Downloads allowed' : 'View only';
    return ListTile(
      key: ValueKey(device.token),
      mouseCursor: SystemMouseCursors.click,
      leading: Badge(
        backgroundColor: device.isActive ? Colors.green : Colors.grey,
        child: const Icon(Icons.devices_other),
      ),
      title: Text(device.name),
      subtitle: Text('$state · $permission'),
      onTap: () => _permissions(device),
      trailing: TextButton(
        onPressed: () => widget.host.remove(device),
        child: const Text('Remove'),
      ),
    );
  }
}

/// Shared by the active Share and Send cards.
class ShareDownloadSwitch extends StatelessWidget {
  const ShareDownloadSwitch({super.key, required this.host});
  final HostController host;

  @override
  Widget build(BuildContext context) => SettingSwitch(
    title: 'Allow downloads',
    description: 'When off, devices can only view supported media.',
    value: host.allowDownloads,
    onChanged: host.setAllowDownloads,
  );
}
