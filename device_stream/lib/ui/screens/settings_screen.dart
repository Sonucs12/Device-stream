import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/app_settings.dart';
import '../../services/network_service.dart';
import '../widgets/action_buttons.dart';
import '../widgets/app_text_field.dart';
import '../widgets/bluetooth_card.dart';
import '../widgets/messages.dart';
import '../widgets/options_sheet.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/setting_switch.dart';
import '../widgets/update_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.updates,
  });

  final SettingsController settings;
  final UpdateController updates;

  Future<void> _edit(
    BuildContext context, {
    required String title,
    required String initial,
    required void Function(String) onSave,
  }) async {
    var text = initial;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: AppTextField(
          initialValue: initial,
          autofocus: true,
          onChanged: (v) => text = v,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) onSave(result.trim());
  }

  Future<void> _chooseLimit(BuildContext context) async {
    final limit = await showOptions<int>(
      context,
      title: 'Devices that can connect at once',
      selected: settings.value.maxDevices,
      options: [
        for (final n in const [1, 2, 3, 5, 10, AppSettings.maxLimit])
          Option(n, n == 1 ? '1 device' : '$n devices'),
      ],
    );
    if (limit != null) {
      settings.update(settings.value.copyWith(maxDevices: limit));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final value = settings.value;
        return PageBody(
          title: 'Settings',
          subtitle: 'Port and VPN changes apply the next time you start '
              'sharing.',
          children: [
            UpdateCard(updates: updates),
            SectionCard(
              icon: Icons.wifi,
              title: 'Network',
              children: [
                ListTile(
                  title: const Text('Device name'),
                  subtitle: Text(value.deviceName),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _edit(
                    context,
                    title: 'Device name',
                    initial: value.deviceName,
                    onSave: (name) {
                      if (name.isEmpty) return;
                      settings.update(value.copyWith(deviceName: name));
                    },
                  ),
                ),
                ListTile(
                  title: const Text('Connected devices limit'),
                  subtitle: Text(
                    'Up to ${value.maxDevices} at the same time',
                  ),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _chooseLimit(context),
                ),
                SettingSwitch(
                  title: 'Show in Nearby devices',
                  value: value.discoverable,
                  onChanged: (on) =>
                      settings.update(value.copyWith(discoverable: on)),
                ),
                ListTile(
                  title: const Text('Port'),
                  subtitle: Text(
                    value.port == 0 ? 'Automatic' : '${value.port}',
                  ),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _edit(
                    context,
                    title: 'Port (0 = automatic)',
                    initial: '${value.port}',
                    onSave: (text) {
                      final port = int.tryParse(text);
                      final valid = port == 0 ||
                          (port != null && port >= 1024 && port <= 65535);
                      if (!valid) {
                        showMessage(
                          context,
                          'Use 0 or 1024 to 65535.',
                          error: true,
                        );
                        return;
                      }
                      settings.update(value.copyWith(port: port));
                    },
                  ),
                ),
              ],
            ),
            BluetoothCard(settings: settings),
            SectionCard(
              icon: Icons.data_usage,
              title: 'Data use',
              children: [
                SettingSwitch(
                  title: 'Use mobile data for file downloads',
                  description:
                      'Off: file downloads over a VPN wait for Wi-Fi. '
                      'Local transfers never use mobile data.',
                  value: value.mobileData,
                  onChanged: (on) =>
                      settings.update(value.copyWith(mobileData: on)),
                ),
                SettingSwitch(
                  title: 'Use mobile data for app updates',
                  description:
                      'Off: ask before downloading an update over mobile data '
                      'or a metered connection.',
                  value: value.mobileDataForUpdates,
                  onChanged: (on) => settings.update(
                    settings.value.copyWith(mobileDataForUpdates: on),
                  ),
                ),
              ],
            ),
            SectionCard(
              icon: Icons.public,
              title: 'Stream over the internet',
              children: [
                SettingSwitch(
                  title: 'Allow VPN connections',
                  description:
                      'For use away from home with a VPN such as Tailscale.',
                  value: value.allowVpn,
                  onChanged: (on) =>
                      settings.update(value.copyWith(allowVpn: on)),
                ),
                const Text(
                  '1. Install Tailscale on both devices and sign in to the '
                  'same account.\n'
                  '2. Turn this on and start sharing.\n'
                  '3. Send the pairing link to the other device and paste it '
                  'in Connect.\n'
                  'This uses internet data, including mobile data.',
                ),
                FutureBuilder<List<String>>(
                  future: localAddresses(allowVpn: value.allowVpn),
                  builder: (_, snapshot) => Text(
                    'Your addresses: ${snapshot.data?.join(', ') ?? '…'}',
                  ),
                ),
              ],
            ),
            SectionCard(
              icon: Icons.palette,
              title: 'Appearance',
              children: [
                ActionButtons(
                  children: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'system', label: Text('System')),
                        ButtonSegment(value: 'light', label: Text('Light')),
                        ButtonSegment(value: 'dark', label: Text('Dark')),
                      ],
                      selected: {value.theme},
                      onSelectionChanged: (s) =>
                          settings.update(value.copyWith(theme: s.first)),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
