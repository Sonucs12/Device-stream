import 'package:flutter/material.dart';

import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';

/// Sharing devices on this network. It rebuilds only when the set changes.
class NearbyList extends StatefulWidget {
  const NearbyList({super.key, required this.onSelected});

  final void Function(NearbyDevice device) onSelected;

  @override
  State<NearbyList> createState() => _NearbyListState();
}

class _NearbyListState extends State<NearbyList> {
  final _devices = ValueNotifier<List<NearbyDevice>>(const []);
  late final _finder = DeviceFinder((found) => _devices.value = found);

  @override
  void initState() {
    super.initState();
    // Without discovery the list stays empty and QR pairing still works.
    _finder.start().catchError((Object _) {});
  }

  @override
  void dispose() {
    _finder.stop();
    _devices.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _devices,
      builder: (context, devices, _) => Column(
        children: [
          Text(
            'Nearby devices',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (devices.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Looking… Start sharing on the other device.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final device in devices)
            Card(
              child: ListTile(
                leading: const Icon(Icons.devices),
                title: Text(device.name),
                subtitle: Text(device.address),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.onSelected(device),
              ),
            ),
        ],
      ),
    );
  }
}
