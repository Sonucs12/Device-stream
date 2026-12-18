import 'package:flutter/material.dart';

import '../../controllers/screen_share_controller.dart';
import '../../core/capture_profile.dart';
import 'settings_row_style.dart';
import 'settings_sheet.dart';

/// The card, viewer and fullscreen viewer all use the same quality sheet.
/// The sheet listens to quality only, never to incoming video frames.
class ScreenQualityButton extends StatelessWidget {
  const ScreenQualityButton({super.key, required this.controller, this.tonal = false, this.dismissOnStop = false});
  final ScreenShareController controller;
  final bool tonal, dismissOnStop;

  Future<void> _open(BuildContext context) => showSettingsSheet(context,
    icon: Icons.tune, title: 'Streaming quality',
    listenable: controller.quality,
    dismissListenable: dismissOnStop ? controller.state : null,
    shouldDismiss: dismissOnStop ? () => controller.state.value != ScreenShareState.viewing : null,
    children: (context) => [
      _choice(context, ScreenQuality.high, 'High quality', 'Up to Full HD • sharper text', Icons.hd_outlined),
      _choice(context, ScreenQuality.low, 'Low quality', 'Smaller frames • less network and CPU usage', Icons.sd_outlined),
    ],
  );

  Widget _choice(BuildContext context, ScreenQuality value, String title, String subtitle, IconData icon) {
    final selected = controller.quality.value == value;
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('screen-quality-${value.name}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Icon(icon, color: selected ? colors.primary : colors.onSurfaceVariant),
      title: Text(title, style: settingsRowTitleStyle(context)),
      subtitle: Text(subtitle, style: settingsRowSubtitleStyle(context)),
      trailing: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? colors.primary : colors.onSurfaceVariant),
      selected: selected,
      onTap: () => controller.setQuality(value),
    );
  }

  @override
  Widget build(BuildContext context) => tonal
    ? IconButton.filledTonal(tooltip: 'Streaming quality',
        onPressed: () => _open(context), icon: const Icon(Icons.settings_outlined))
    : IconButton(tooltip: 'Streaming quality',
        onPressed: () => _open(context), icon: const Icon(Icons.settings_outlined));
}
