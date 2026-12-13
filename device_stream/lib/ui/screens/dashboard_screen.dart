import 'package:flutter/material.dart';

import '../../controllers/connections_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../controllers/update_controller.dart';
import '../widgets/connected_devices.dart';
import '../widgets/smooth_scroll.dart';
import '../widgets/update_card.dart';
import '../widgets/viewing_list.dart';

/// The first page: the two things the app does, and what is happening now.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.host,
    required this.updates,
    required this.connections,
    required this.transfers,
    required this.onShare,
    required this.onWatch,
  });

  final HostController host;
  final UpdateController updates;
  final ConnectionsController connections;
  final TransferController transfers;
  final VoidCallback onShare;
  final VoidCallback onWatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SmoothScroll(
      builder: (context, controller) => SingleChildScrollView(
        controller: controller,
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Row(
                spacing: 14,
                children: [
                  Image.asset('assets/logo.png', width: 56, height: 56),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DeviceStream',
                          style: theme.textTheme.headlineMedium,
                        ),
                        Row(
                          spacing: 6,
                          children: [
                            Icon(Icons.lock, size: 16, color: colors.primary),
                            const Expanded(
                              child: Text(
                                'Encrypted · No internet or cloud needed',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              UpdateCard(updates: updates, onlyWhenAvailable: true),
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
                  return box.maxWidth >= 600
                      ? Row(
                          spacing: 16,
                          children: [
                            Expanded(child: share),
                            Expanded(child: watch),
                          ],
                        )
                      : Column(spacing: 16, children: [share, watch]);
                },
              ),
              ListenableBuilder(
                listenable: host,
                builder: (_, _) => host.isSharing
                    ? ConnectedDevices(host: host)
                    : const SizedBox.shrink(),
              ),
              ViewingList(connections: connections, transfers: transfers),
            ],
          ),
        ),
      ),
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
