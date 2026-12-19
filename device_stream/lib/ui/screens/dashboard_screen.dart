import 'package:flutter/material.dart';

import '../../controllers/connections_controller.dart';
import '../../controllers/ecosystem_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../widgets/connected_devices.dart';
import '../widgets/listen_select.dart';
import '../widgets/page_body.dart';
import '../widgets/viewing_list.dart';

/// The first page: the two things the app does, and what is happening now.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.host,
    required this.connections,
    required this.transfers,
    required this.onShare,
    required this.onWatch,
    required this.ecosystem,
    required this.onEcosystem,
  });

  final HostController host;
  final ConnectionsController connections;
  final TransferController transfers;
  final VoidCallback onShare;
  final VoidCallback onWatch;
  final EcosystemController ecosystem;
  final VoidCallback onEcosystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([host, connections]),
      builder: (_, _) => PageBody(
      title: 'MyStream',
      maxWidth: 760,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final share = ListenableBuilder(
              listenable: host,
              builder: (_, _) => _ActionCard(
                icon: Icons.wifi_tethering,
                title: host.isSharing ? 'Sharing is on' : 'Share files',
                detail: host.isSharing
                    ? 'Tap to see the code and connected devices'
                    : 'Let your other devices watch from this one',
                colors: [colors.primary, colors.tertiary],
                onTap: onShare,
              ),
            );
            final watch = _ActionCard(
              icon: Icons.live_tv,
              title: 'Watch files',
              detail: 'Find a device or scan its code',
              colors: [colors.secondary, colors.primary],
              onTap: onWatch,
            );
            final link = ListenSelect<({bool enabled, bool connected, String? peer})>(
              listenable: ecosystem,
              select: () => (enabled: ecosystem.enabled, connected: ecosystem.connected, peer: ecosystem.peer),
              builder: (_, state) => _ActionCard(
                icon: Icons.devices,
                title: state.connected ? 'Ecosystem connected' : state.enabled ? 'Ecosystem is on' : 'Ecosystem',
                detail: state.connected
                    ? 'Paired with ${state.peer ?? 'your device'}'
                    : 'Sync text, links and screenshots between your devices',
                colors: [colors.tertiary, colors.secondary],
                onTap: onEcosystem,
              ),
            );
            return box.maxWidth >= 600
                ? Row(
                    spacing: 16,
                    children: [
                      Expanded(child: share),
                      Expanded(child: watch),
                      Expanded(child: link),
                    ],
                  )
                : PageCardGroup(children: [share, watch, link]);
          },
        ),
        if (host.isSharing || connections.items.isNotEmpty)
          PageCardGroup(children: [
            if (host.isSharing) ConnectedDevices(host: host),
            if (connections.items.isNotEmpty)
              ViewingList(connections: connections, transfers: transfers),
          ]),
      ],
    ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final onColor = Theme.of(context).colorScheme.onPrimary;
    return Material(
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(24),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          mouseCursor: SystemMouseCursors.click,
          child: SizedBox(
            width: double.infinity,
            height: 190,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 44, color: onColor),
                  const Spacer(),
                  Text(
                    title,
                    style: text.headlineSmall?.copyWith(color: onColor),
                  ),
                  Text(detail, style: TextStyle(color: onColor)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
