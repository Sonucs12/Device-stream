import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/app_settings.dart';
import '../../services/link_opener.dart';
import '../../services/installation_analytics.dart';
import '../../services/network_service.dart';
import '../navigation.dart';
import '../widgets/action_buttons.dart';
import '../widgets/bluetooth_card.dart';
import '../widgets/dialogs.dart';
import '../widgets/messages.dart';
import '../widgets/muted_text.dart';
import '../widgets/options_sheet.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/share_app_card.dart';
import '../widgets/setting_switch.dart';
import '../widgets/listen_select.dart';
import '../widgets/settings_row_style.dart';
import '../widgets/update_card.dart';
import 'about_screen.dart';
import 'free_movies_screen.dart';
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
    final result = await promptText(context, title: title, initial: initial);
    if (result != null) onSave(result.trim());
  }

  Future<void> _chooseLimit(BuildContext context) async {
    final limit = await showOptions<int>(
      context,
      title: 'Devices that can connect at once',
      selected: settings.value.maxDevices,
      options: [
        for (final n in const [1, 2, 3, AppSettings.maxLimit])
          Option(n, n == 1 ? '1 device' : '$n devices'),
      ],
    );
    if (limit != null) {
      settings.update(settings.value.copyWith(maxDevices: limit));
    }
  }

  Future<void> _getTailscale(BuildContext context) async {
    final opened = await openExternal(ExternalLink.tailscale);
    if (!opened && context.mounted) {
      showMessage(context, 'Open tailscale.com/download in your browser.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
          title: 'Settings',
          children: [
            PageCardGroup(children: [
              ListenSelect<({String name, int limit, int port})>(
                listenable: settings,
                select: () => (name: settings.value.deviceName, limit: settings.value.maxDevices, port: settings.value.port),
                builder: (context, value) => SectionCard(
                icon: Icons.wifi,
                title: 'Network',
                children: [
                  _EditRow(
                    title: 'Device name',
                    subtitle: value.name,
                    onTap: () => _edit(
                      context,
                      title: 'Device name',
                      initial: value.name,
                      onSave: (name) {
                        if (name.isEmpty) return;
                        settings.update(settings.value.copyWith(deviceName: name));
                      },
                    ),
                  ),
                  _EditRow(
                    title: 'Connected devices limit',
                    subtitle: 'Up to ${value.limit} at the same time',
                    onTap: () => _chooseLimit(context),
                  ),
                  SettingSwitch.listen(
                    title: 'Show in Nearby devices', listenable: settings,
                    select: () => settings.value.discoverable,
                    onChanged: (on) => settings.update(settings.value.copyWith(discoverable: on)),
                  ),
                  _EditRow(
                    title: 'Port',
                    subtitle: value.port == 0 ? 'Automatic' : '${value.port}',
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
                        settings.update(settings.value.copyWith(port: port));
                      },
                    ),
                  ),
                ],
              )),
              BluetoothCard(settings: settings),
            ]),
            PageCardGroup(children: [
              SectionCard(
                icon: Icons.data_usage,
                title: 'Data use',
                children: [
                  SettingSwitch.listen(
                    title: 'Mobile data for downloads',
                    description: 'Allow VPN file downloads over mobile data.',
                    listenable: settings, select: () => settings.value.mobileData,
                    onChanged: (on) => settings.update(settings.value.copyWith(mobileData: on)),
                  ),
                  SettingSwitch.listen(
                    title: 'Auto download updates',
                    description: 'Download on launch using Wi-Fi or mobile data.',
                    listenable: settings, select: () => settings.value.autoDownloadUpdates,
                    onChanged: (on) => settings.update(
                      settings.value.copyWith(autoDownloadUpdates: on),
                    ),
                  ),
                ],
              ),
              ListenSelect<bool>(
                listenable: settings, select: () => settings.value.allowVpn,
                builder: (context, allowVpn) => SectionCard(
                icon: Icons.public,
                title: 'Stream over the internet',
                children: [
                  SettingSwitch(
                    title: 'Allow VPN connections',
                    description: 'Connect from different networks.',
                    value: allowVpn,
                    onChanged: (on) =>
                        settings.update(settings.value.copyWith(allowVpn: on)),
                  ),
                  if (allowVpn) ...[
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
                    const MutedText('Uses internet data, including mobile data.'),
                    ActionButtons(
                      children: [
                        OutlinedButton(
                          onPressed: () => _getTailscale(context),
                          child: const Text('Get Tailscale'),
                        ),
                      ],
                    ),
                    FutureBuilder<List<String>>(
                      future: localAddresses(allowVpn: allowVpn),
                      builder: (_, snapshot) => Text(
                        'Your addresses: ${snapshot.data?.join(', ') ?? '…'}',
                      ),
                    ),
                  ],
                ],
              )),
            ]),
            ListenSelect<String>(listenable: settings, select: () => settings.value.theme,
              builder: (context, selectedTheme) => SectionCard(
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
                      selected: {selectedTheme},
                      onSelectionChanged: (s) =>
                          settings.update(settings.value.copyWith(theme: s.first)),
                    ),
                  ],
                ),
              ],
            )),
            if (InstallationAnalytics.configured)
              SectionCard(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy',
                children: [
                  SettingSwitch.listen(
                    title: 'Share installation statistics',
                    description: 'Optional daily report: random installation ID, platform and build. No files, clipboard or account data.',
                    listenable: settings, select: () => settings.value.installationAnalytics,
                    onChanged: (on) => settings.update(
                      settings.value.copyWith(installationAnalytics: on)),
                  ),
                  const MutedText('Off by default. Turning this off stops future reports; previously counted installations remain in aggregate statistics.'),
                ],
              ),
            const SectionCard(
              icon: Icons.movie_outlined,
              title: 'Free movies',
              children: [
                _PageRow(
                  icon: Icons.search,
                  title: 'Search free movies',
                  subtitle: 'Public domain films to watch or download',
                  page: FreeMoviesScreen(),
                ),
              ],
            ),
            SectionCard(
              icon: Icons.info_outline,
              title: 'About & guide',
              children: const [
                _PageRow(
                  icon: Icons.info_outline,
                  title: 'About MyStream',
                  subtitle: 'Purpose, developer and license',
                  page: AboutScreen(),
                ),
                _PageRow(
                  icon: Icons.menu_book_outlined,
                  title: 'User guide',
                  subtitle: 'Connect, stream and fix common problems',
                  page: UserGuideScreen(),
                ),
              ],
            ),
            const ShareAppCard(),
            UpdateCard(updates: updates),
          ],
        );
  }
}

class _EditRow extends StatelessWidget {
  const _EditRow({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(title, style: settingsRowTitleStyle(context)),
        subtitle: Text(subtitle, style: settingsRowSubtitleStyle(context)),
        trailing: const Icon(Icons.edit),
        onTap: onTap,
      );
}

/// A row that opens another page.
class _PageRow extends StatelessWidget {
  const _PageRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.page,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget page;

  @override
  Widget build(BuildContext context) => ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title, style: settingsRowTitleStyle(context)),
        subtitle: Text(subtitle, style: settingsRowSubtitleStyle(context)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => pushPage<void>(context, page),
      );
}
