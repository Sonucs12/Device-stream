import 'dart:io';

import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/app_settings.dart';
import '../../services/android_bridge.dart';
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
import 'about_screen.dart';
import 'user_guide_screen.dart';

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

  Future<void> _getTailscale(BuildContext context) async {
    var opened = false;
    try {
      if (Platform.isAndroid) {
        opened = await AndroidBridge.openTailscale();
      } else if (Platform.isWindows) {
        final result = await Process.run('cmd', [
          '/c', 'start', '', 'https://tailscale.com/download',
        ]);
        opened = result.exitCode == 0;
      }
    } catch (_) {
      // Report the fallback below if the browser could not be opened.
    }
    if (!opened && context.mounted) {
      showMessage(context, 'Open tailscale.com/download in your browser.', error: true);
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
                  title: 'Mobile data for downloads',
                  description: 'Allow file downloads over VPN.',
                  value: value.mobileData,
                  onChanged: (on) =>
                      settings.update(value.copyWith(mobileData: on)),
                ),
                SettingSwitch(
                  title: 'Mobile data for updates',
                  description: 'Download app updates without asking.',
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
                  description: 'Connect from different networks.',
                  value: value.allowVpn,
                  onChanged: (on) =>
                      settings.update(value.copyWith(allowVpn: on)),
                ),
                if (value.allowVpn) ...[
                  const Divider(),
                  Text(
                    'How to connect',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const Text(
                    '1. Install Tailscale on both devices.\n'
                    '2. Sign in with the same account and connect Tailscale.\n'
                    '3. Enable VPN connections and start or restart sharing.\n'
                    '4. Paste the pairing link on the other device in Connect.',
                  ),
                  Text(
                    'Uses internet data, including mobile data.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  ActionButtons(
                    children: [
                      OutlinedButton(
                        onPressed: () => _getTailscale(context),
                        child: const Text('Get Tailscale'),
                      ),
                    ],
                  ),
                  FutureBuilder<List<String>>(
                    future: localAddresses(allowVpn: value.allowVpn),
                    builder: (_, snapshot) => Text(
                      'Your addresses: ${snapshot.data?.join(', ') ?? '…'}',
                    ),
                  ),
                ],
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
            SectionCard(
              icon: Icons.info_outline,
              title: 'About & guide',
              children: [
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                  title: const Text('About DeviceStream'),
                  subtitle: const Text('Purpose, developer and license'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
                  ),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: Icon(Icons.menu_book_outlined, color: Theme.of(context).colorScheme.primary),
                  title: const Text('User guide'),
                  subtitle: const Text('Connect, stream and fix common problems'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const UserGuideScreen()),
                  ),
                ),
              ],
            ),
            UpdateCard(updates: updates),
          ],
        );
      },
    );
  }
}
