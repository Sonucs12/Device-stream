import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../../controllers/host_controller.dart';
import '../../core/tls_identity.dart';
import '../../models/receive_info.dart';
import '../../models/nearby_device.dart';
import '../../services/discovery_service.dart';
import '../../services/identity_store.dart';
import 'nearby_list.dart';
import '../../host/session_registry.dart';
import '../../services/shared_files.dart';
import '../../services/storage_service.dart';
import '../navigation.dart';
import 'busy_button.dart';
import 'dialog_details.dart';
import 'dialogs.dart';
import 'file_name_text.dart';
import 'messages.dart';
import 'network_setup.dart';
import 'qr_code.dart';
import 'section_card.dart';
import 'share_drop_zone.dart';
import 'transfer_actions.dart';
import 'transfer_device_list.dart';
import 'send_success_card.dart';
import 'edge_scroll_area.dart';

/// Draft selection does not change the active share.
class SendFilesCard extends StatefulWidget {
  const SendFilesCard({super.key, required this.host, required this.onShowCode});
  final HostController host;
  final VoidCallback onShowCode;

  @override
  State<SendFilesCard> createState() => _SendFilesCardState();
}

class _SendFilesCardState extends State<SendFilesCard> {
  HostController get host => widget.host;
  final _selected = <String>{};
  List<String> _publicSelection = const [];
  bool _picking = false;
  bool _dragging = false;
  Future<void> _pendingAdds = Future<void>.value();
  int? _sentCount;
  int _successRevision = 0;

  @override
  void initState() {
    super.initState();
    host.sendReceipt.addListener(_sent);
    SharedFiles.transferQueue.addListener(_takeShared);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeShared());
  }

  /// Files shared from another app and sent here with "Transfer".
  void _takeShared() {
    final paths = SharedFiles.transferQueue.value;
    if (paths.isEmpty || !mounted) return;
    SharedFiles.transferQueue.value = const [];
    unawaited(_add(paths));
  }

  @override
  void didUpdateWidget(covariant SendFilesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != host) {
      oldWidget.host.sendReceipt.removeListener(_sent);
      host.sendReceipt.addListener(_sent);
    }
  }

  @override
  void dispose() {
    SharedFiles.transferQueue.removeListener(_takeShared);
    host.sendReceipt.removeListener(_sent);
    super.dispose();
  }

  void _sent() {
    final receipt = host.sendReceipt.value;
    if (!mounted || receipt == null || !_selected.any(receipt.paths.contains)) return;
    setState(() {
      _selected.removeAll(receipt.paths);
      if (_selected.isEmpty) {
        _sentCount = receipt.count;
        _successRevision++;
      }
    });
    _publicSelection = const [];
    // Do not withdraw other pending requests when a batch completes.
  }

  Future<void> _pick() async {
    if (_picking || host.busy || host.hasActiveSends) return;
    setState(() => _picking = true);
    try {
      await _add(await pickFilesToSend(FileType.any));
    } catch (_) {
      if (mounted) showMessage(context, 'Could not select files.', error: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _add(List<String> paths) {
    // A rapid second drop must finish validation before the send snapshot.
    final next = _pendingAdds.then((_) => _appendFiles(paths));
    _pendingAdds = next.catchError((Object _) {
      if (mounted) showMessage(context, 'Could not add files.', error: true);
    });
    return _pendingAdds;
  }

  Future<void> _appendFiles(List<String> paths) async {
    final files = <String>[];
    for (final path in paths) {
      if (await FileSystemEntity.type(path) == FileSystemEntityType.file) {
        files.add(p.normalize(path));
      }
    }
    if (!mounted || host.hasActiveSends) return;
    if (files.length != paths.length) showMessage(context, 'Only files can be sent. Folders were skipped.');
    final before = _selected.length;
    setState(() {
      for (final file in files) {
        if (Platform.isWindows && _selected.any((old) => old.toLowerCase() == file.toLowerCase())) continue;
        _selected.add(file);
      }
      if (_selected.length != before) _sentCount = null;
    });
    if (_selected.length != before) _withdrawDraftOffers();
  }

  void _withdrawDraftOffers() {
    final hadOffer = host.isSending;
    _publicSelection = const [];
    host.withdrawSendRequests();
    if (hadOffer && mounted) showMessage(context, 'Send request cancelled. Select a device to send again.');
  }

  void _removeSelected(String path) {
    if (host.busy || host.hasActiveSends) return;
    setState(() => _selected.remove(path));
    _withdrawDraftOffers();
  }

  Future<void> _sendTo(ClientSession device) async {
    await _pendingAdds;
    if (!mounted) return;
    final files = List<String>.of(_selected);
    if (files.isEmpty || host.busy) return;
    final message = await host.offerToConnected(device, () async => files);
    if (mounted && message.isNotEmpty) showMessage(context, message);
  }

  bool get _publicMatches => host.hasPublicSend &&
      _publicSelection.length == _selected.length &&
      _selected.containsAll(_publicSelection);

  Future<bool> _preparePublic() async {
    await _pendingAdds;
    if (!mounted) return false;
    if (_selected.isEmpty || host.busy) return false;
    if (_publicMatches) return true;
    if (!await ensurePairingNetwork(context, allowVpn: host.settings.value.allowVpn) || !mounted) return false;
    if (host.hasLiveViewers) {
      final replace = await confirmDialog(
        context,
        title: 'Replace the current share?',
        message: 'Sending to a new device replaces the current share and disconnects its viewers. To keep a connection, choose it from Connected devices.',
        action: 'Continue',
      );
      if (!replace || !mounted) return false;
    }
    await _pendingAdds;
    if (!mounted) return false;
    final files = List<String>.of(_selected);
    if (files.isEmpty) return false;
    await host.startFiles(() async => files, forTransfer: true);
    if (!mounted) return false;
    if (host.error != null) showMessage(context, host.error!, error: true);
    if (!host.hasPublicSend || host.error != null) return false;
    _publicSelection = files;
    return true;
  }

  Future<void> _nearby() async {
    if (_selected.isEmpty || host.busy) return;
    if (!await ensurePairingNetwork(context, allowVpn: host.settings.value.allowVpn) || !mounted) return;
    await IdentityStore.instance.load();
    if (!mounted) return;
    final target = await showDialog<Object>(context: context, builder: (dialogContext) =>
      ListenableBuilder(listenable: host.devices, builder: (context, _) {
        final connected = host.devices.value.where((d) => d.isActive && !d.revoked).toList();
        return NearbyList(
          inDialog: true, port: receiverDiscoveryPort,
          emptyMessage: 'Open Transfers on the receiving device. Nearby devices appear automatically.',
          connectedDevices: connected.isEmpty ? null : TransferDeviceList(children: [
            for (final session in connected) TransferDeviceRow(
              key: ValueKey(session.token), name: session.name,
              status: host.canDownload(session) ? 'Connected' : 'Downloads disabled',
              onTap: host.canDownload(session) ? () => Navigator.pop(dialogContext, session) : null,
            ),
          ]),
          excludeDevice: (device) => connected.any((session) =>
            session.address == device.address && session.name == device.name),
          onSelected: (device) => Navigator.pop(dialogContext, device),
        );
      }),
    );
    if (!mounted || target == null) return;
    if (target is ClientSession) {
      if (target.isActive && !target.revoked && host.canDownload(target)) await _sendTo(target);
      else showMessage(context, 'Device is no longer available.', error: true);
      return;
    }
    if (target is! NearbyDevice) return;
    final device = target;
    if (!await _preparePublic() || !mounted) return;
    final share = host.pairing;
    if (share == null) return;
    final receiver = ReceiveInfo(hosts: [device.address], port: device.port,
      key: '', fingerprint: device.fingerprint);
    // Use the same sharing host code as the ordinary file pairing flow.
    final message = await withPairingVerification(context,
      deviceName: device.name, code: verificationCode(share.fingerprint),
      connect: () => host.sendTo(receiver, nearby: true),
    );
    if (mounted) showMessage(context, message);
  }

  Future<void> _qr() async {
    if (await _preparePublic() && mounted) await _showSendCode(context);
  }

  Future<void> _scan() async {
    if (await _preparePublic() && mounted) await scanAndSend(context, host);
  }

  Future<void> _showSendCode(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.hasPublicSend ? host.pairing : null;
        return AlertDialog(
          scrollable: true,
          title: const DialogHeading(title: 'Send files · Sender QR'),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (pairing == null)
                  const Text('Sending has stopped.')
                else ...[
                  const Text('On the receiving phone, open Transfers → Receive files → Scan to receive.', textAlign: TextAlign.center),
                  QrCode(pairing.encode()),
                  const Text('On Windows, select Nearby on the sending device instead.', textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
          actions: [
            if (pairing != null)
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: pairing.encode()));
                  if (context.mounted) showMessage(context, 'Sender link copied.');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy link'),
              ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        );
      },
    ),
  );

  Widget _selection(bool enabled) {
    final desktop = Platform.isWindows;
    final child = _selected.isEmpty && _sentCount != null && !_dragging
      ? SendSuccessCard(key: ValueKey(_successRevision), count: _sentCount!,
          onMore: enabled ? _pick : null)
      : _selected.isEmpty ? ShareDropZone(
      enabled: enabled, onFiles: _pick,
      externalDrop: desktop, externalDragging: _dragging && enabled,
    ) : SelectedSendFiles(
      paths: _selected.toList(), enabled: enabled, onAdd: _pick,
      externalDragging: _dragging && enabled,
      onRemove: _removeSelected,
    );
    if (!desktop) return child;
    // Keep the plugin target mounted when the first file changes the list UI.
    return DropTarget(
      key: const ValueKey('send-file-drop-target'),
      onDragEntered: (_) { if (enabled && mounted) setState(() => _dragging = true); },
      onDragExited: (_) { if (mounted) setState(() => _dragging = false); },
      onDragDone: (details) {
        if (!mounted) return;
        setState(() => _dragging = false);
        if (!enabled) return;
        final paths = details.files.map((file) => file.path)
            .where((path) => path.isNotEmpty).toSet().toList();
        if (paths.isNotEmpty) unawaited(_add(paths));
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([host, host.devices]),
    builder: (context, _) {
      final connected = host.devices.value.where((d) => d.isActive && !d.revoked).toList();
      final enabled = !_picking && !host.busy && !host.hasActiveSends;
      return SectionCard(
        icon: LucideIcons.send,
        title: 'Send files',
        children: [
          _selection(enabled),
          if (_selected.isNotEmpty || _sentCount != null) ...[
            if (connected.isNotEmpty)
              TransferDeviceList(
                children: [
                  for (final device in connected)
                    TransferDeviceRow(
                      key: ValueKey(device.token),
                      name: device.name,
                      status: !host.canDownload(device) ? 'Downloads disabled' : device.transferItems.isNotEmpty ? 'Waiting for acceptance' : 'Connected',
                      onTap: enabled && _selected.isNotEmpty && host.canDownload(device) ? () => _sendTo(device) : null,
                    ),
                ],
              ),
            if (_selected.isNotEmpty) TransferActionGrid(
              minColumnWidth: Platform.isAndroid ? 116 : 176,
              centerIncompleteRow: Platform.isAndroid,
              children: [
                TransferOutlineButton(label: 'Show QR', icon: LucideIcons.qrCode, onPressed: enabled ? _qr : null),
                TransferOutlineButton(label: 'Nearby', icon: LucideIcons.radar, onPressed: enabled ? _nearby : null),
                if (Platform.isAndroid)
                  BusyButton(label: 'Scan to send', icon: LucideIcons.scanLine, onPressed: enabled ? _scan : null,
                    // Tighter side padding so the label stays on one line in a half-width cell.
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12))),
              ],
            ),
          ],
          if (host.hasActiveSends)
            Center(child: BusyButton(
              kind: ButtonKind.outlined, label: 'Stop sending', busyLabel: 'Stopping…',
              icon: Icons.stop, onPressed: host.busy ? null : host.stopSending,
            )),
        ],
      );
    },
  );
}

/// Removing a draft file does not delete it from storage.
class SelectedSendFiles extends StatefulWidget {
  const SelectedSendFiles({super.key, required this.paths, required this.enabled, required this.onAdd, required this.onRemove, this.onDrop, this.externalDragging = false});
  final List<String> paths;
  final bool enabled;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  final Future<void> Function(List<String>)? onDrop;
  final bool externalDragging;

  @override
  State<SelectedSendFiles> createState() => _SelectedSendFilesState();
}

class _SelectedSendFilesState extends State<SelectedSendFiles> {
  bool _dragging = false;

  void _setDragging(bool value) {
    if (mounted && _dragging != value) setState(() => _dragging = value);
  }

  @override
  void didUpdateWidget(covariant SelectedSendFiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.onDrop == null) _dragging = false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final list = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              child: EdgeScrollArea(builder: (context, controller) => ListView.builder(
              controller: controller,
              shrinkWrap: true,
              primary: false,
              itemCount: widget.paths.length,
              itemBuilder: (context, index) {
                final path = widget.paths[index];
                return ListTile(
                  key: ValueKey(path),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: const VisualDensity(vertical: -2),
                  leading: Icon(Icons.check_circle, color: colors.primary),
                  title: FileNameText(p.basename(path)),
                  trailing: IconButton(
                    tooltip: 'Remove file',
                    onPressed: widget.enabled ? () => widget.onRemove(path) : null,
                    icon: const Icon(Icons.delete_outline),
                  ),
                );
              },
            ))),
          ),
          Center(child: IconButton(
            tooltip: 'Add files',
            onPressed: widget.enabled ? widget.onAdd : null,
            icon: Icon(Icons.add, color: colors.primary),
          )),
        ],
      ),
    );
    final content = Stack(
        children: [
          list,
          if ((_dragging || widget.externalDragging) && widget.enabled)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  key: const ValueKey('selected-files-drop-preview'),
                  foregroundPainter: DashedDropBorder(colors.primary),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(colors.primary.withValues(alpha: .12), colors.surfaceContainerHighest),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Center(child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                          CustomPaint(size: const Size(96, 63), painter: DropArt(colors)),
                          Text('Release to add files', style: Theme.of(context).textTheme.titleSmall),
                        ]),
                      )),
                    ),
                  ),
                ),
              ),
            ),
        ],
    );
    final drop = widget.onDrop;
    if (drop == null) return content;
    return DropTarget(
      onDragEntered: (_) { if (widget.enabled) _setDragging(true); },
      onDragExited: (_) => _setDragging(false),
      onDragDone: (details) async {
        _setDragging(false);
        if (!widget.enabled) return;
        final dropped = details.files.map((file) => file.path)
            .where((path) => path.isNotEmpty).toSet().toList();
        if (dropped.isNotEmpty) await drop(dropped);
      },
      child: content,
    );
  }
}
