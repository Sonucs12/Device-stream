import 'package:flutter/material.dart';

import 'dialog_details.dart';

import '../../controllers/update_controller.dart';
import '../../core/formatters.dart';
import '../../services/update_service.dart';
import 'action_buttons.dart';
import 'busy_button.dart';
import 'section_card.dart';
import 'messages.dart';

/// Update status and buttons shown in Settings.
class UpdateCard extends StatelessWidget {
  const UpdateCard({
    super.key,
    required this.updates,
  });

  final UpdateController updates;

  Future<UpdateDataConsent> _confirmMobileData(
    BuildContext context,
    UpdateInfo update,
  ) async {
    if (!context.mounted) return UpdateDataConsent.cancel;
    var always = false;
    final choice = await showDialog<UpdateDataConsent>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const DialogHeading(title: 'Download using mobile data?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Build ${update.build} requires ${formatBytes(update.size)}. '
                'Your mobile or metered connection may use your data plan.',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Always allow app updates using mobile data'),
                value: always,
                onChanged: (value) => setState(() => always = value ?? false),
              ),
            ],
          ),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, UpdateDataConsent.cancel),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                always ? UpdateDataConsent.always : UpdateDataConsent.once,
              ),
              child: const Text('Download now'),
            ),
          ],
        ),
      ),
    );
    return choice ?? UpdateDataConsent.cancel;
  }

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
        final bytes = updates.windowsDownloadBytes;
        final current = updates.status == UpdateStatus.current;
        final managed = next?.isVelopack == true;
        final total = managed ? bytes?.total ?? next?.size ?? 0 : next?.size ?? 0;
        final received = managed ? bytes?.received ?? 0 : (updates.progress * total).round();
        final preparing = managed && bytes?.preparing == true;
        final fraction = total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : 0.0;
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
            if (downloading) ...[
              // Android may take a moment to begin; show that, not a stuck 0%.
              LinearProgressIndicator(value: preparing || received == 0 ? null : total > 0 ? fraction : null),
              Text(preparing
                  ? '${formatBytes(received)} of ${formatBytes(total)} · Preparing update…'
                  : received == 0
                      ? 'Starting download…'
                      : '${formatBytes(received)} of ${formatBytes(total)} · ${(fraction * 100).floor()}%'),
            ],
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
                        : () => _runUpdate(context, () => updates.install(
                              confirmMobileData: (next) =>
                                  _confirmMobileData(context, next),
                            )),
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
