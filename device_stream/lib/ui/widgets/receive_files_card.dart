import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../client/remote_client.dart';
import '../../controllers/connections_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/formatters.dart';
import '../../core/tls_identity.dart';
import '../../models/nearby_device.dart';
import '../../models/pairing_info.dart';
import '../../models/remote_entry.dart';
import '../browse.dart';
import '../screens/scan_screen.dart';
import 'busy_button.dart';
import 'dialog_details.dart';
import 'file_icon.dart';
import 'messages.dart';
import 'nearby_list.dart';
import 'receive_dialog.dart';
import 'section_card.dart';
import 'transfer_actions.dart';

enum _ReceiveChoice { download, browse }

/// A receiver uses the existing authenticated file server and transfer queue.
class ReceiveFilesCard extends StatefulWidget {
  const ReceiveFilesCard({
    super.key,
    required this.transfers,
    required this.settings,
    required this.connections,
  });

  final TransferController transfers;
  final SettingsController settings;
  final ConnectionsController connections;

  @override
  State<ReceiveFilesCard> createState() => _ReceiveFilesCardState();
}

class _ReceiveFilesCardState extends State<ReceiveFilesCard> with RestorationMixin {
  late final _receiveRoute = RestorableRouteFuture<PairingInfo>(
    onPresent: (navigator, arguments) => navigator.restorablePush(ReceiveDialog.route, arguments: arguments),
    onComplete: (invite) {
      if (invite != null && mounted) unawaited(_run(() => _receiveInvite(invite)));
    },
  );

  @override
  String get restorationId => 'transfer_receive';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_receiveRoute, 'receive_qr');
  }

  @override
  void dispose() {
    _receiveRoute.dispose();
    super.dispose();
  }
  bool _busy = false;
  String? _status;
  String? _verificationCode;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _verificationCode = null;
    });
    try {
      await action();
    } on RemoteException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Could not receive files. Check the connection.',
            error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = null;
          _verificationCode = null;
        });
      }
    }
  }

  String get _myName => widget.settings.value.deviceName;

  void _showCode() {
    if (!_busy && !_receiveRoute.isPresent) {
      _receiveRoute.present([true, widget.settings.value.allowVpn]);
    }
  }

  Future<void> _scan() => _run(() async {
        final value = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (_) => ScanScreen(
              accepts: (value) => PairingInfo.tryParse(value) != null,
            ),
          ),
        );
        if (value == null || !mounted) return;
        final invite = PairingInfo.tryParse(value);
        if (invite != null) await _receiveInvite(invite);
      });

  Future<void> _nearby() => _run(() async {
        final device = await showDialog<NearbyDevice>(
          context: context,
          builder: (dialogContext) => NearbyList(
            inDialog: true,
            connections: widget.connections,
            onSelected: (device) => Navigator.pop(dialogContext, device),
          ),
        );
        if (device == null || !mounted) return;
        final existing = widget.connections.find(device.fingerprint);
        if (existing != null && existing.online) {
          await _review(existing.client, owned: false);
          return;
        }
        setState(() {
          _status = 'Ask the other device to allow access if the code matches.';
          _verificationCode = verificationCode(device.fingerprint);
        });
        final client = await RemoteClient.request(device, _myName);
        await _review(client);
      });

  Future<void> _receiveInvite(PairingInfo invite) async {
    setState(() => _status = 'Connecting…');
    final client = await RemoteClient.join(invite, _myName);
    await _review(client);
  }

  Future<void> _review(RemoteClient client, {bool owned = true}) async {
    var retained = !owned;
    try {
      if (!mounted) return;
      setState(() {
        _status = 'Reading file list…';
        _verificationCode = null;
      });
      final entries = await client.list('');
      if (!mounted) return;
      final files = entries.where((entry) => !entry.isDirectory).toList();
      final hasFolders = entries.any((entry) => entry.isDirectory);
      if (files.isEmpty && !hasFolders) {
        showMessage(context, 'This device has no shared files.');
        return;
      }
      final choice = await showDialog<_ReceiveChoice>(
        context: context,
        builder: (_) => _IncomingFilesDialog(
          sender: client.deviceName,
          files: files,
          hasFolders: hasFolders,
          allowDownloads: client.downloadsAllowed.value,
        ),
      );
      if (!mounted || choice == null) return;
      if (owned) {
        widget.connections.add(client);
        retained = true;
      }
      if (choice == _ReceiveChoice.browse) {
        await openBrowser(
          context,
          client: client,
          transfers: widget.transfers,
          connections: widget.connections,
        );
      } else {
        final message = await widget.transfers.addAll(client, files);
        if (mounted) showMessage(context, message);
      }
    } finally {
      if (!retained) {
        try {
          await client.leave();
        } finally {
          client.close();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      icon: LucideIcons.download,
      title: 'Receive files',
      children: [
        Text(
          _status ?? 'Connect to a device to receive files.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        if (_verificationCode != null)
          VerificationCodePanel(code: _verificationCode!),
        if (Platform.isAndroid)
          BusyButton(
            label: 'Show QR code',
            icon: LucideIcons.qrCode,
            onPressed: _busy ? null : _showCode,
          ),
        TransferActionGrid(
          minColumnWidth: Platform.isAndroid ? 116 : 176,
          children: [
            if (Platform.isAndroid)
              TransferOutlineButton(
                label: 'Scan QR',
                icon: LucideIcons.scanLine,
                onPressed: _busy ? null : _scan,
              )
            else
              BusyButton(
                label: 'Show QR code',
                icon: LucideIcons.qrCode,
                onPressed: _busy ? null : _showCode,
              ),
            TransferOutlineButton(
              label: 'Nearby',
              icon: LucideIcons.radar,
              onPressed: _busy ? null : _nearby,
            ),
          ],
        ),
      ],
    );
  }
}

class _IncomingFilesDialog extends StatelessWidget {
  const _IncomingFilesDialog({
    required this.sender,
    required this.files,
    required this.hasFolders,
    required this.allowDownloads,
  });

  final String sender;
  final List<RemoteEntry> files;
  final bool hasFolders;
  final bool allowDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = files.fold<int>(0, (total, file) => total + file.size);
    return AlertDialog(
      title: const DialogHeading(icon: LucideIcons.download, title: 'Incoming files'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 12,
              children: [
                Icon(LucideIcons.monitor, color: theme.colorScheme.primary, size: 30),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sender, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${files.length} files · ${formatBytes(size)}'),
                    ],
                  ),
                ),
              ],
            ),
            if (!allowDownloads)
              const Text('Downloads are disabled by the sharing device.'),
            const Divider(height: 24),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final file in files)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(fileIcon(file.name), color: theme.colorScheme.primary),
                      title: Text(file.name),
                      subtitle: Text(formatBytes(file.size)),
                    ),
                  if (hasFolders)
                    const Text('Shared folders are available under Browse files.'),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Decline'),
        ),
        if (hasFolders || !allowDownloads)
          OutlinedButton(
            onPressed: () => Navigator.pop(context, _ReceiveChoice.browse),
            child: const Text('Browse files'),
          ),
        if (files.isNotEmpty && allowDownloads)
          FilledButton(
            onPressed: () => Navigator.pop(context, _ReceiveChoice.download),
            child: const Text('Accept'),
          ),
      ],
    );
  }
}
