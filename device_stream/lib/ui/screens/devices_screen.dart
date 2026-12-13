import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../host/session_registry.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';

/// The devices that can read your share, with a way to remove each one.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, required this.host});

  final HostController host;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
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
      builder: (context, devices, _) => PageBody(
        title: 'Devices',
        subtitle: 'Who can see your shared files.',
        children: [
          SectionCard(
            icon: Icons.devices,
            title: 'Connected (${devices.length})',
            children: [
              if (devices.isEmpty) const Text('No device is connected.'),
              for (final device in devices) _tile(device),
            ],
          ),
          if (devices.isNotEmpty)
            const Text(
              'Removing a device stops its access at once and replaces your '
              'QR code.',
            ),
        ],
      ),
    );
  }

  Widget _tile(ClientSession device) => ListTile(
        key: ValueKey(device.token),
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          Icons.circle,
          size: 14,
          color: device.isActive ? Colors.green : Colors.grey,
        ),
        title: Text(device.name),
        subtitle: Text(
          '${device.address} · ${device.isActive ? 'Active' : 'Idle'}',
        ),
        trailing: TextButton(
          onPressed: () => widget.host.remove(device),
          child: const Text('Remove'),
        ),
      );
}
