import 'package:flutter/material.dart';

import '../../controllers/update_controller.dart';
import '../../services/update_service.dart';
import 'action_buttons.dart';
import 'section_card.dart';

/// Update status and buttons. With [onlyWhenAvailable] it stays hidden until
/// there is something to install.
class UpdateCard extends StatelessWidget {
  const UpdateCard({
    super.key,
    required this.updates,
    this.onlyWhenAvailable = false,
  });

  final UpdateController updates;
  final bool onlyWhenAvailable;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final next = updates.update;
        if (onlyWhenAvailable && next == null) return const SizedBox.shrink();
        final downloading = updates.status == UpdateStatus.downloading;
        return SectionCard(
          icon: Icons.system_update,
          title: next == null ? 'App update' : 'Update available',
          children: [
            Text(
              appBuild == 0
                  ? 'This is a local build.'
                  : next == null
                      ? 'Installed: build $appBuild'
                      : 'Build ${next.build} is ready. You have $appBuild.',
            ),
            if (updates.status == UpdateStatus.current)
              const Text('You have the latest version.'),
            if (updates.message != null) Text(updates.message!),
            if (downloading) LinearProgressIndicator(value: updates.progress),
            ActionButtons(
              children: [
                if (next != null)
                  FilledButton.icon(
                    onPressed: updates.busy ? null : updates.install,
                    icon: const Icon(Icons.download),
                    label: Text(downloading ? 'Downloading…' : 'Update now'),
                  )
                else
                  OutlinedButton(
                    onPressed:
                        updates.busy || appBuild == 0 ? null : updates.check,
                    child: const Text('Check for updates'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
