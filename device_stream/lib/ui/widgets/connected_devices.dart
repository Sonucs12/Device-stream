import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../host/session_registry.dart';
import 'section_card.dart';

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

  Widget _tile(ClientSession device) => ListTile(
        key: ValueKey(device.token),
        leading: Badge(
          backgroundColor: device.isActive ? Colors.green : Colors.grey,
          child: const Icon(Icons.devices_other),
        ),
        title: Text(device.name),
        subtitle: Text(
          !device.isActive
              ? 'Disconnected'
              : device.streams > 0
                  ? 'Streaming now'
                  : 'Connected',
        ),
        trailing: TextButton(
          onPressed: () => widget.host.remove(device),
          child: const Text('Remove'),
        ),
      );
}
