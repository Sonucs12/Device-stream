import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../core/formatters.dart';
import '../../services/update_service.dart';
import '../../services/velopack_update.dart';
import 'action_buttons.dart';
import 'busy_button.dart';
import 'section_card.dart';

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
          title: const Text('Download using mobile data?'),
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final next = updates.update;
        final downloading = updates.status == UpdateStatus.downloading;
        final installing = updates.status == UpdateStatus.installing;
        final downloaded = updates.hasDownloadedUpdate;
        return SectionCard(
          icon: Icons.system_update,
          title: next == null ? 'App update' : 'Update available',
          children: [
            Text(
              appBuild == 0
                  ? 'This is a local build.'
                  : next == null
                      ? 'Installed: build $appBuild'
                      : 'Build ${next.build} is ready '
                          '(${formatBytes(next.size)}${next.isVelopack ? ' full package' : ''}). You have $appBuild.',
            ),
            if (isVelopackInstallation)
              const Text('Windows installer updates · Only changed files when available.'),
            if (updates.status == UpdateStatus.current)
              const Text('You have the latest version.'),
            if (downloaded && !downloading)
              const Text('Download complete. Ready to install.'),
            if (updates.message != null) Text(updates.message!),
            if (downloading) ...[
              LinearProgressIndicator(value: updates.progress),
              if (next?.isVelopack == true)
                Text('${(updates.progress * 100).floor()}%')
              else Text(
                '${formatBytes((updates.progress * (next?.size ?? 0)).round())}'
                ' of ${formatBytes(next?.size ?? 0)} · '
                '${(updates.progress * 100).floor()}%',
              ),
            ],
            ActionButtons(
              children: [
                if (next != null)
                  BusyButton(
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
                        : () => updates.install(
                              confirmMobileData: (next) =>
                                  _confirmMobileData(context, next),
                            ),
                  )
                else
                  BusyButton(
                    kind: ButtonKind.outlined,
                    label: 'Check for updates',
                    busyLabel: 'Checking…',
                    icon: Icons.refresh,
                    busy: updates.status == UpdateStatus.checking,
                    onPressed: appBuild == 0 ? null : updates.check,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
