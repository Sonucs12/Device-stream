import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/connections_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../navigation.dart';
import 'online_dot.dart';
import 'section_card.dart';

/// Devices you are connected to. Hidden when there are none.
class ViewingList extends StatelessWidget {
  const ViewingList({
    super.key,
    required this.connections,
    required this.transfers,
    this.onOpen,
  });

  final ConnectionsController connections;
  final TransferController transfers;
  final Future<void> Function(RemoteClient)? onOpen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: connections,
      builder: (context, _) {
        final items = connections.items;
        if (items.isEmpty) return const SizedBox.shrink();
        return SectionCard(
          icon: Icons.live_tv,
          title: 'You are connected to (${items.length})',
          children: [
            for (final item in items)
              ListTile(
                mouseCursor: SystemMouseCursors.click,
                leading: const Icon(Icons.devices),
                title: Text(item.client.deviceName),
                subtitle: OnlineDot(
                  online: item.online,
                  label: !item.online
                      ? 'Not reachable'
                      : item.shareRequest.isNotEmpty
                          ? 'Incoming files available'
                          : item.watching == null
                          ? 'Connected'
                          : 'Viewing ${item.watching}',
                ),
                trailing: IconButton(
                  onPressed: () => connections.disconnect(item.client),
                  icon: const Icon(Icons.link_off),
                  tooltip: 'Disconnect',
                ),
                onTap: () => onOpen != null ? onOpen!(item.client) : openBrowser(
                  context,
                  client: item.client,
                  transfers: transfers,
                  connections: connections,
                ),
              ),
          ],
        );
      },
    );
  }
}
