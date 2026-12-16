import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../controllers/host_controller.dart';
import '../../core/tls_identity.dart';
import '../../models/nearby_device.dart';
import '../../models/receive_info.dart';
import '../../models/shared_item.dart';
import '../../services/discovery_service.dart';
import '../widgets/dialog_details.dart';
import '../widgets/nearby_list.dart';
import '../../services/storage_service.dart';
import '../navigation.dart';
import '../widgets/action_buttons.dart';
import '../widgets/busy_button.dart';
import '../widgets/connected_devices.dart';
import '../widgets/dialogs.dart';
import '../widgets/share_drop_zone.dart';
import '../widgets/messages.dart';
import '../widgets/outgoing_transfers.dart';
import '../widgets/page_body.dart';
import '../widgets/qr_code.dart';
import '../widgets/section_card.dart';
import '../widgets/shared_items_card.dart';

class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, required this.host, this.activeTab});
  final ValueNotifier<bool>? activeTab;

  final HostController host;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

typedef _SharePageState = ({String? link, bool busy, bool nearby});

class _ShareScreenState extends State<ShareScreen> {
  HostController get host => widget.host;
  ValueNotifier<bool>? get activeTab => widget.activeTab;
  late _SharePageState _page;

  _SharePageState _snapshot() => (
    link: host.hasBrowsableShare ? host.pairing?.encode() : null,
    busy: host.busy,
    nearby: !host.hasPublicSend && host.sharedItems.isNotEmpty,
  );

  void _changed() {
    final next = _snapshot();
    if (next != _page && mounted) setState(() => _page = next);
  }

  @override
  void initState() {
    super.initState();
    _page = _snapshot();
    host.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant ShareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != host) {
      oldWidget.host.removeListener(_changed);
      host.addListener(_changed);
    }
    _page = _snapshot();
  }

  @override
  void dispose() {
    host.removeListener(_changed);
    super.dispose();
  }

  Future<void> _shareEverything(BuildContext context) async {
    final yes = await confirmDialog(
      context,
      title: 'Share all phone files?',
      message: 'Connected devices will be able to view and, if allowed, '
          'download every file on this phone, including private ones. They '
          'cannot change or delete anything.',
      action: 'Share all',
    );
    if (yes) await host.start(() async => phoneStorageRoot);
  }

  Future<void> _stop(BuildContext context) async {
    final active = host.devices.value.where((d) => d.isActive).length;
    if (active > 0) {
      final yes = await confirmDialog(
        context,
        title: 'Stop sharing?',
        message: active == 1
            ? '1 connected device will be disconnected.'
            : '$active connected devices will be disconnected.',
        action: 'Stop sharing',
      );
      if (!yes) return;
    }
    await host.stop();
  }

  Future<void> _copy(BuildContext context, String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) showMessage(context, 'Pairing link copied.');
  }

  @override
  Widget build(BuildContext context) {
    final link = _page.link;
    return PageBody(
          title: 'Share',
          children: [
            if (link == null) _chooser(context) else ...[
              SectionCard(
                icon: Icons.folder_shared,
                title: 'Sharing now',
                children: [
                  _SharedSelections(host: host),
                  OutgoingTransfers(host: host, embedded: true, activeTab: activeTab, direct: false),
                  ActionButtons(
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => _stop(context),
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop sharing'),
                      ),
                    ],
                  ),
                ],
              ),
              ConnectedDevices(host: host,
                nearby: _page.nearby
                    ? _NearbyViewers(host: host, activeTab: activeTab) : null,
              ),
              SectionCard(
                icon: Icons.qr_code,
                title: 'Invite a device',
                children: [
                  RepaintBoundary(child: QrCode(link)),
                  const Text(
                    'Scan this code or use the link to request access. '
                    'Approve new devices before they can view shared files.',
                    textAlign: TextAlign.center,
                  ),
                  ActionButtons(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _copy(context, link),
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy link'),
                      ),
                      if (Platform.isAndroid)
                        BusyButton(
                          kind: ButtonKind.outlined,
                          label: 'Scan to send',
                          busyLabel: 'Connecting…',
                          icon: Icons.qr_code_scanner,
                          onPressed: () => scanAndSend(context, host),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        );
  }

  Widget _chooser(BuildContext context) => SectionCard(
        icon: Icons.folder_open,
        title: 'Choose what to share',
        children: [
          ShareDropZone(
            enabled: !host.busy,
            onDrop: Platform.isWindows
                ? (paths) => host.startFiles(() async => paths)
                : null,
            onFiles: () => host.startFiles(() => pickFilesToSend(FileType.any)),
            onFolder: () => host.start(FilePicker.getDirectoryPath),
            // Android's folder picker does not allow the storage root.
            onAll: Platform.isAndroid ? () => _shareEverything(context) : null,
          ),
        ],
      );
}

typedef _SelectionRow = ({String id, String label, List<SharedItem> items});

/// Only rebuild when the actual visible selection changes, not when a
/// download starts, finishes or reports progress. Immutable lists are reused.
class _SharedSelections extends StatefulWidget {
  const _SharedSelections({required this.host});
  final HostController host;

  @override
  State<_SharedSelections> createState() => _SharedSelectionsState();
}

class _SharedSelectionsState extends State<_SharedSelections> {
  late List<_SelectionRow> _rows;

  List<_SelectionRow> _snapshot() => [
    if (widget.host.shareDisplayItems.isNotEmpty)
      (id: 'default', label: 'Default share', items: widget.host.shareDisplayItems),
    for (final device in widget.host.devices.value)
      if (device.isActive && !device.revoked && device.shareDisplayItems != null)
        (id: device.token, label: device.name, items: device.shareDisplayItems!),
  ];

  void _changed() {
    final next = _snapshot();
    if (!listEquals(next, _rows) && mounted) setState(() => _rows = next);
  }

  @override
  void initState() {
    super.initState();
    _rows = _snapshot();
    widget.host.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant _SharedSelections oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host) {
      oldWidget.host.removeListener(_changed);
      widget.host.addListener(_changed);
    }
    _rows = _snapshot();
  }

  @override
  void dispose() {
    widget.host.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      for (final row in _rows)
        SharedItemsCard(key: ValueKey(row.id), label: row.label, items: row.items),
    ],
  );
}

class _NearbyViewers extends StatefulWidget {
  const _NearbyViewers({required this.host, this.activeTab});
  final HostController host;
  final ValueNotifier<bool>? activeTab;

  @override
  State<_NearbyViewers> createState() => _NearbyViewersState();
}

class _NearbyViewersState extends State<_NearbyViewers> {
  String? _inviting;

  Future<void> _invite(NearbyDevice device) async {
    final host = widget.host;
    final share = host.pairing;
    if (_inviting != null || share == null || host.hasPublicSend ||
        host.sharedItems.isEmpty || host.busy) return;
    setState(() => _inviting = device.fingerprint);
    try {
      final target = ReceiveInfo(hosts: [device.address], port: device.port,
        key: '', fingerprint: device.fingerprint);
      final message = await withPairingVerification(context,
        deviceName: device.name, code: verificationCode(share.fingerprint),
        connect: () => host.sendTo(target, nearby: true),
      );
      if (mounted) showMessage(context, message);
    } finally {
      if (mounted) setState(() => _inviting = null);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      const Divider(height: 16),
      Text('Nearby devices', style: Theme.of(context).textTheme.titleSmall),
      NearbyList(
        activeTab: widget.activeTab, port: watchInvitationPort,
        connecting: _inviting,
        emptyMessage: 'Open Watch on the other device to connect.',
        excludeDevice: (device) => widget.host.devices.value.any((session) =>
          !session.revoked && session.isActive &&
          session.address == device.address && session.name == device.name),
        onSelected: _invite,
      ),
    ],
  );
}
