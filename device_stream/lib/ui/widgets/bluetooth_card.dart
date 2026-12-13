import 'dart:io';

import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../services/android_bridge.dart';
import 'action_buttons.dart';
import 'section_card.dart';

/// Streaming without Wi-Fi, over a Bluetooth network set up in the system.
class BluetoothCard extends StatelessWidget {
  const BluetoothCard({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final value = settings.value;
    final android = Platform.isAndroid;
    return SectionCard(
      icon: Icons.bluetooth,
      title: 'Stream over Bluetooth',
      children: [
        SwitchListTile(
          mouseCursor: SystemMouseCursors.click,
          title: const Text('Bluetooth mode'),
          subtitle: const Text('Turn on when there is no Wi-Fi.'),
          value: value.bluetooth,
          onChanged: (on) => settings.update(value.copyWith(bluetooth: on)),
        ),
        Text(
          android
              ? '1. Pair the phone and the computer.\n'
                  '2. Turn Wi-Fi off and Bluetooth tethering on.\n'
                  '3. Connect from the computer, then pair here by QR or link.'
              : '1. Pair the computer and the phone.\n'
                  '2. Turn on Bluetooth tethering on the phone.\n'
                  '3. Open Devices and Printers, right-click the phone, '
                  'Connect using → Access point.\n'
                  '4. Pair in the app by QR or link.',
        ),
        const Text('Bluetooth is slow: good for music and photos, not HD video.'),
        ActionButtons(
          children: [
            OutlinedButton(
              onPressed: () => android
                  ? AndroidBridge.openSettings('bluetooth')
                  : Process.run('cmd', ['/c', 'start', 'ms-settings:bluetooth']),
              child: const Text('Bluetooth settings'),
            ),
            OutlinedButton(
              onPressed: () => android
                  ? AndroidBridge.openSettings('tether')
                  : Process.run('control', ['printers']),
              child: Text(android ? 'Tethering' : 'Devices and Printers'),
            ),
          ],
        ),
      ],
    );
  }
}
