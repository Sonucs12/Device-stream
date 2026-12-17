import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../core/formatters.dart';
import '../../services/update_service.dart';
import 'action_buttons.dart';
import 'busy_button.dart';
import 'section_card.dart';
import 'messages.dart';
import 'progress_line.dart';

/// Update status and buttons shown in Settings.
class UpdateCard extends StatelessWidget {
  const UpdateCard({
    super.key,
    required this.updates,
  });

  final UpdateController updates;

  Future<void> _runUpdate(BuildContext context, Future<void> Function() action) async {
    await action();
    if (context.mounted && updates.status == UpdateStatus.failed) {
      showMessage(context, updates.message ?? 'Could not update. Try again.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final next = updates.update;
        final downloading = updates.status == UpdateStatus.downloading;
        final installing = updates.status == UpdateStatus.installing;
        final downloaded = updates.hasDownloadedUpdate;
        final current = updates.status == UpdateStatus.current;
        final total = updates.downloadTotal;
        return SectionCard(
          icon: Icons.system_update,
          title: next == null ? 'App update' : 'Update available',
          spacing: 6,
          children: [
            Text(
              appBuild == 0
                  ? 'This is a local build.'
                  : next == null
                      ? 'Build $appBuild${current ? ' · Up to date' : ' installed'}'
                      : '${downloading ? 'Downloading' : 'Latest'} build ${next.build} (${formatBytes(total)})',
            ),

            if (downloaded && !downloading)
              const Text('Download complete. Ready to install.'),
            if (updates.message != null && updates.status != UpdateStatus.failed && !(current && next == null)) Text(updates.message!),
            if (downloading) _DownloadProgress(updates),
            ActionButtons(
              children: [
                if (next != null)
                  BusyButton(
                    // Android can suspend Flutter immediately when its installer
                    // opens. Do not leave the button midway through a color
                    // transition between enabled and disabled states.
                    // All colors still come from the native Material theme.
                    style: const ButtonStyle(animationDuration: Duration.zero),
                    label: downloaded && next.isVelopack ? 'Install and restart' : downloaded ? 'Install update' : 'Update now',
                    busyLabel: installing
                        ? 'Preparing installation…'
                        : downloading
                            ? 'Downloading…'
                            : 'Preparing…',
                    icon: downloaded ? Icons.system_update : Icons.download,
                    busy: updates.busy,
                    onPressed: updates.busy
                        ? null
                        : () => _runUpdate(context, updates.install),
                  )
                else
                  BusyButton(
                    kind: ButtonKind.outlined,
                    label: 'Check for updates',
                    busyLabel: 'Checking…',
                    icon: Icons.refresh,
                    busy: updates.status == UpdateStatus.checking,
                    onPressed: appBuild == 0 ? null : () => _runUpdate(context, updates.check),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Rebuilds on every received chunk; the rest of the card does not.
class _DownloadProgress extends StatelessWidget {
  const _DownloadProgress(this.updates);
  final UpdateController updates;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: updates.downloadTick,
    builder: (context, _, __) {
      final next = updates.update;
      final bytes = updates.windowsDownloadBytes;
      final managed = next?.isVelopack == true;
      final total = updates.downloadTotal;
      final received = managed ? bytes?.received ?? 0 : (updates.progress * total).round();
      final preparing = managed && bytes?.preparing == true;
      final fraction = total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0.0;
      // Android may take a moment to begin; show that, not a stuck 0%.
      return ProgressLine(
        value: preparing || received == 0 ? null : total > 0 ? fraction : null,
        text: preparing
            ? '${formatBytes(received)} of ${formatBytes(total)} · Preparing update…'
            : received == 0
                ? 'Starting download…'
                : '${formatBytes(received)} of ${formatBytes(total)} · ${(fraction * 100).floor()}%',
      );
    },
  );
}
