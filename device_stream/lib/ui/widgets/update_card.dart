import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../core/formatters.dart';
import '../../services/update_service.dart';
import 'busy_button.dart';
import 'settings_row_style.dart';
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
    if (!context.mounted) return;
    if (updates.status == UpdateStatus.failed) {
      showMessage(context, updates.message ?? 'Could not update. Try again.', error: true);
    } else if (updates.message != null && updates.status == UpdateStatus.available) {
      showMessage(context, updates.message!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final next = updates.update;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final downloading = updates.status == UpdateStatus.downloading;
        final downloaded = updates.hasDownloadedUpdate;
        final current = updates.status == UpdateStatus.current && next == null;
        final failed = updates.status == UpdateStatus.failed;
        final status = switch (updates.status) {
          UpdateStatus.checking => 'Checking for updates…',
          UpdateStatus.preparing => 'Preparing update…',
          UpdateStatus.downloading => 'Downloading update…',
          UpdateStatus.installing => 'Preparing installation…',
          UpdateStatus.permissionRequired => 'Installation permission required',
          UpdateStatus.readyToInstall => 'Update ready to install',
          UpdateStatus.failed => next == null ? 'Could not check for updates' : 'Update failed',
          _ => current ? 'App is latest version' : next != null ? 'App update available' : 'App update',
        };
        final accent = current ? const Color(0xFF2E9D62) :
          failed ? colors.error : next != null ? const Color(0xFFE8B54B) : colors.primary;
        final foreground = current ? Colors.white :
          failed ? colors.onError : next != null ? const Color(0xFF332300) : colors.onPrimary;
        return Card(child: Padding(padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            Row(spacing: 12, children: [
              CircleAvatar(radius: 21, backgroundColor: accent, foregroundColor: foreground,
                child: Icon(current ? Icons.check_rounded : failed ? Icons.error_outline :
                  next != null ? Icons.system_update_rounded : Icons.system_update_outlined, size: 23)),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
                Text(status, style: settingsRowTitleStyle(context)),
                Text(next != null
                      ? 'Build ${next.build} available · ${appBuild > 0 ? "Build $appBuild installed" : "Local build"}'
                      : appBuild > 0 ? 'Build $appBuild' : 'Local build',
                  style: theme.textTheme.bodySmall),
              ])),
            ]),
            if (downloading) _DownloadProgress(updates),
            if (updates.status == UpdateStatus.permissionRequired)
              const Text('Allow installation from this source.'),
            if (updates.status == UpdateStatus.readyToInstall &&
                (updates.message?.contains('blocked') == true ||
                 updates.message?.contains('could not install') == true ||
                 updates.message?.contains('cancelled') == true))
              Text(updates.message!, style: theme.textTheme.bodySmall),
            if (next != null)
              BusyButton(
                style: const ButtonStyle(animationDuration: Duration.zero),
                label: downloaded && next.isVelopack ? 'Install and restart' : downloaded ? 'Install update' : 'Download update',
                busyLabel: updates.status == UpdateStatus.installing ? 'Preparing installation…' :
                  downloading ? 'Downloading…' : 'Preparing…',
                icon: downloaded ? Icons.system_update : Icons.download,
                busy: updates.busy,
                onPressed: updates.busy ? null : () => _runUpdate(context,
                  downloaded ? updates.install : updates.download),
              )
            else
              BusyButton(kind: ButtonKind.outlined, label: 'Check for updates', busyLabel: 'Checking…',
                busy: updates.busy, onPressed: appBuild == 0 || updates.busy ? null : () => _runUpdate(context, updates.check)),
          ]),
        ));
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
            ? 'Preparing update…'
            : received == 0
                ? 'Starting download…'
                : '${formatBytes(received)} / ${formatBytes(total)} · ${(fraction * 100).floor()}%',
      );
    },
  );
}
