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

enum _ReceiveChoice { download, browse, watch }

typedef _ReceiveDecision = ({_ReceiveChoice choice, List<RemoteEntry> files});

/// A receiver uses the existing authenticated file server and transfer queue.
class ReceiveFilesCard extends StatefulWidget {
  const ReceiveFilesCard({
    super.key,
    required this.transfers,
    required this.settings,
    required this.connections,
    this.onWatch,
  });

  final TransferController transfers;
  final SettingsController settings;
  final ConnectionsController connections;
  final VoidCallback? onWatch;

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
        final client = await widget.connections.connect(device.fingerprint, () {
          if (mounted) setState(() {
            _status = 'Ask the other device to allow access if the code matches.';
            _verificationCode = verificationCode(device.fingerprint);
          });
          return RemoteClient.request(device, _myName);
        }, port: device.port);
        await _review(client);
      });

  Future<void> _receiveInvite(PairingInfo invite) async {
    setState(() => _status = 'Connecting…');
    final client = await widget.connections.connect(invite.fingerprint, () => RemoteClient.join(invite, _myName), port: invite.port);
    await _review(client);
  }

  Future<void> _receiveConnected(Connection connection) => _run(() async {
    // Never create another session just to download from an existing one.
    final client = await widget.connections.connect(connection.client.fingerprint, () async {
      throw const RemoteException('Access was removed. Connect to this device again using Nearby.');
    });
    await _review(client);
  });

  Future<void> _review(RemoteClient client) async {
      if (!mounted) return;
      setState(() {
        _status = 'Reading file list…';
        _verificationCode = null;
      });
      await client.ping();
      final hasOffer = client.transferOffer.isNotEmpty;
      final entries = hasOffer ? await client.listTransferFiles() : await client.list('');
      if (!mounted) return;
      final files = entries.where((entry) => !entry.isDirectory).toList();
      final hasFolders = entries.any((entry) => entry.isDirectory);
      if (files.isEmpty && !hasFolders) {
        showMessage(context, 'This device has no shared files.');
        return;
      }
      final choice = await showDialog<_ReceiveDecision>(
        context: context,
        builder: (_) => _IncomingFilesDialog(
          sender: client.deviceName,
          files: files,
          hasFolders: hasFolders,
          downloadsAllowed: client.downloadsAllowed,
        ),
      );
      if (!mounted || choice == null) return;
      if (choice.choice != _ReceiveChoice.download) {
        final watch = choice.choice == _ReceiveChoice.watch;
        if (watch) widget.onWatch?.call();
        await openBrowser(
          context,
          client: client,
          transfers: widget.transfers,
          connections: widget.connections,
          downloadOnly: !watch,
        );
      } else {
        final message = await widget.transfers.addAll(client, choice.files);
        if (mounted) showMessage(context, message);
      }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      icon: LucideIcons.download,
      title: 'Receive files',
      subtitle: Text(
          _status ?? 'Connect to a device to receive files.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.3,
          ),
        ),
      children: [
        if (_verificationCode != null)
          VerificationCodePanel(code: _verificationCode!),
        ListenableBuilder(
          listenable: widget.connections,
          builder: (context, _) {
            final devices = widget.connections.items;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                if (devices.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 2,
                      children: [
                        const Text('Connected devices', style: TextStyle(fontWeight: FontWeight.w600)),
                        for (final device in devices)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: const VisualDensity(vertical: -2),
                            leading: const Icon(Icons.devices_other),
                            title: Text(device.client.deviceName),
                            subtitle: Text(device.transferOffer.isNotEmpty ? 'Incoming files available' : device.online ? 'Connected' : 'Not reachable'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _busy ? null : () => _receiveConnected(device),
                          ),
                      ],
                    ),
                  ),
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
          },
        ),
      ],
    );
  }
}

class _IncomingFilesDialog extends StatefulWidget {
  const _IncomingFilesDialog({
    required this.sender,
    required this.files,
    required this.hasFolders,
    required this.downloadsAllowed,
  });

  final String sender;
  final List<RemoteEntry> files;
  final bool hasFolders;
  final ValueNotifier<bool> downloadsAllowed;

  @override
  State<_IncomingFilesDialog> createState() => _IncomingFilesDialogState();
}

class _IncomingFilesDialogState extends State<_IncomingFilesDialog> {
  late final _selected = widget.files.map((file) => file.path).toSet();

  void _setSelected(RemoteEntry file, bool checked) => setState(() {
    if (checked) {
      _selected.add(file.path);
    } else {
      _selected.remove(file.path);
    }
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: widget.downloadsAllowed,
    builder: (context, allowDownloads, _) {
      final theme = Theme.of(context);
      final files = widget.files;
      final selected = files.where((file) => _selected.contains(file.path)).toList();
      final size = (allowDownloads ? selected : files).fold<int>(0, (total, file) => total + file.size);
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
                        Text(widget.sender, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(allowDownloads
                            ? '${selected.length} of ${files.length} selected · ${formatBytes(size)}'
                            : '${files.length} files · ${formatBytes(size)}'),
                      ],
                    ),
                  ),
                ],
              ),
              if (!allowDownloads)
                const Text('Downloads are disabled by the sharing device. You can still view supported media in Watch.'),
              const Divider(height: 24),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (allowDownloads && files.isNotEmpty)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Select all'),
                        value: _selected.length == files.length,
                        onChanged: (all) => setState(() {
                          _selected.clear();
                          if (all == true) _selected.addAll(files.map((file) => file.path));
                        }),
                      ),
                    for (final file in files)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(fileIcon(file.name), color: theme.colorScheme.primary),
                        title: Text(file.name),
                        subtitle: Text(formatBytes(file.size)),
                        trailing: allowDownloads ? Checkbox(
                          value: _selected.contains(file.path),
                          onChanged: (checked) => _setSelected(file, checked == true),
                        ) : null,
                        onTap: allowDownloads ? () => _setSelected(file, !_selected.contains(file.path)) : null,
                      ),
                    if (widget.hasFolders && allowDownloads)
                      const Text('Open folders to select files for download.'),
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
          if (!allowDownloads)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, (choice: _ReceiveChoice.watch, files: <RemoteEntry>[])),
              child: const Text('Open in Watch'),
            ),
          if (widget.hasFolders && allowDownloads)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, (choice: _ReceiveChoice.browse, files: <RemoteEntry>[])),
              child: const Text('Select from folders'),
            ),
          if (files.isNotEmpty && allowDownloads)
            FilledButton(
              onPressed: selected.isEmpty ? null : () => Navigator.pop(context, (choice: _ReceiveChoice.download, files: selected)),
              child: Text('Accept (${selected.length})'),
            ),
        ],
      );
    },
  );
}
