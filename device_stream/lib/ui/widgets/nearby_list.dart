import 'package:flutter/material.dart';

import '../../controllers/connections_controller.dart';
import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';
import 'busy_button.dart';
import 'online_dot.dart';

/// Sharing devices on this network. Connected ones are marked.
class NearbyList extends StatefulWidget {
  const NearbyList({
    super.key,
    required this.connections,
    required this.onSelected,
    this.connecting,
  });

  final ConnectionsController connections;

  /// Fingerprint of the device being connected to, which shows a spinner.
  final String? connecting;
  final void Function(NearbyDevice device) onSelected;

  @override
  State<NearbyList> createState() => _NearbyListState();
}

class _NearbyListState extends State<NearbyList> {
  final _devices = ValueNotifier<List<NearbyDevice>>(const []);
  late final _finder = DeviceFinder((found) => _devices.value = found);
  late final _changes = Listenable.merge([_devices, widget.connections]);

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
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_devices.value.isEmpty)
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Expanded(child: Text('Searching for devices…')),
                  ],
                ),
                Text('Start sharing on the other device.'),
              ],
            ),
          for (final device in _devices.value) _tile(device),
        ],
      ),
    );
  }

  Widget _tile(NearbyDevice device) {
    final connected = widget.connections.find(device.fingerprint) != null;
    return ListTile(
      mouseCursor: SystemMouseCursors.click,
      leading: const Icon(Icons.devices),
      title: Text(device.name),
      subtitle: connected
          ? const OnlineDot(online: true, label: 'Connected · Open files')
          : null,
      trailing: widget.connecting == device.fingerprint
          ? const LoadingSpinner()
          : const Icon(Icons.chevron_right),
      onTap: () => widget.onSelected(device),
    );
  }
}
