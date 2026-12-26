import 'dart:io';

import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../services/android_bridge.dart';
import 'action_buttons.dart';
import 'section_card.dart';
import 'setting_switch.dart';
import 'listen_select.dart';

/// Streaming without Wi-Fi, over a Bluetooth network set up in the system.
class BluetoothCard extends StatelessWidget {
  const BluetoothCard({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final android = Platform.isAndroid;
    return ListenSelect<bool>(listenable: settings, select: () => settings.value.bluetooth,
      builder: (context, enabled) => SectionCard(
      icon: Icons.bluetooth,
      title: 'Stream over Bluetooth',
      children: [
        SettingSwitch(
          title: 'Bluetooth mode',
          description: 'Prefer a connected Bluetooth network even when Wi-Fi is on.',
          value: enabled,
          onChanged: (on) => settings.update(settings.value.copyWith(bluetooth: on)),
        ),
        if (enabled) ...[
          const Divider(),
          Text(
            'How to connect',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(
            android
                ? '1. Pair the phone and the computer.\n'
                    '2. Turn on Bluetooth tethering. Wi-Fi can stay on.\n'
                    '3. Connect from the computer, then pair here by QR or link.'
                : '1. Pair the computer and the phone.\n'
                    '2. Turn on Bluetooth tethering on the phone.\n'
                    '3. Open Devices and Printers, right-click the phone, '
                    'Connect using → Access point.\n'
                    '4. Pair in the app by QR or link.',
          ),
          const Text('Best for music and photos, not HD video.'),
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
      ],
    ));
  }
}
