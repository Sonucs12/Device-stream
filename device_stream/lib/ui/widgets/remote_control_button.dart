import 'package:flutter/material.dart';

import '../../controllers/remote_control_controller.dart';

/// Ask to control the shown device, or stop controlling it.
class RemoteControlButton extends StatelessWidget {
  const RemoteControlButton({super.key, required this.control, this.tonal = false});
  final RemoteControlController control;
  final bool tonal;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<RemoteControlState>(
    valueListenable: control.state,
    builder: (context, state, _) {
      final on = state == RemoteControlState.controlling;
      final waiting = state == RemoteControlState.requesting;
      final tooltip = on ? 'Stop controlling' : waiting ? 'Waiting for permission…' : 'Control this device';
      final icon = Icon(on ? Icons.touch_app : Icons.touch_app_outlined);
      final press = waiting ? null : on ? control.stop : control.request;
      return tonal
          ? IconButton.filledTonal(tooltip: tooltip, icon: icon, onPressed: press, isSelected: on)
          : IconButton(tooltip: tooltip, icon: icon, onPressed: press,
              color: on ? Theme.of(context).colorScheme.primaryContainer : null);
    },
  );
}
