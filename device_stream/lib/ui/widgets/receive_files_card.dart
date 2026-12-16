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
import '../../models/pairing_info.dart';
import '../../models/device_kind.dart';
import '../../models/remote_entry.dart';
import '../../host/offer_receiver.dart';
import '../../services/discovery_service.dart';
import '../../services/identity_store.dart';
import '../../services/network_service.dart';
import '../navigation.dart';
import '../../services/pairing_service.dart';
import 'busy_button.dart';
import 'dialog_details.dart';
import 'file_icon.dart';
import 'messages.dart';
import 'receive_dialog.dart';
import 'receive_files_graphic.dart';
import 'section_card.dart';
import 'transfer_actions.dart';
import 'online_dot.dart';
import 'file_name_text.dart';
import 'transfer_device_list.dart';
import 'edge_scroll_area.dart';
import '../../core/offer_prompt_gate.dart';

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
    this.activeTab,
  });

  final TransferController transfers;
  final SettingsController settings;
  final ConnectionsController connections;
  final VoidCallback? onWatch;
  final ValueNotifier<bool>? activeTab;

  @override
  State<ReceiveFilesCard> createState() => _ReceiveFilesCardState();
}

class _ReceiveFilesCardState extends State<ReceiveFilesCard> with RestorationMixin, WidgetsBindingObserver {
  late final _receiveRoute = RestorableRouteFuture<PairingInfo>(
    onPresent: (navigator, arguments) => navigator.restorablePush(ReceiveDialog.route, arguments: arguments),
    onComplete: (invite) {
      if (invite != null && mounted) unawaited(_run(() => _receiveInvite(invite)));
      else if (mounted) _syncReceiver();
    },
  );

  @override
  String get restorationId => 'transfer_receive';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_receiveRoute, 'receive_qr');
  }

  OfferReceiver? _nearbyReceiver;
  DiscoveryResponder? _nearbyDiscovery;
  final _ready = ValueNotifier(false);
  Timer? _receiverRetry;
  bool _startingReceiver = false;
  bool _handlingOffer = false;
  bool _routeCurrent = false;
  int _receiverGeneration = 0;
  final _prompts = OfferPromptGate();
  bool _promptScheduled = false;

  bool get _foreground => WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool get _active => mounted && _foreground && (widget.activeTab?.value ?? true);
  bool get _canListen => _active && _routeCurrent && !_busy && !_receiveRoute.isPresent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.activeTab?.addListener(_syncReceiver);
    widget.connections.addListener(_schedulePrompt);
    widget.settings.addListener(_syncReceiver);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _syncReceiver();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncReceiver();

  void _syncReceiver() {
    _schedulePrompt();
    if (!_active || (!_canListen && !_handlingOffer)) {
      _receiverRetry?.cancel();
      _receiverRetry = null;
      _stopReceiver();
      return;
    }
    if (_handlingOffer || !_canListen) return;
    _receiverRetry ??= Timer.periodic(const Duration(seconds: 4), (_) => _startReceiver());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _canListen) unawaited(_startReceiver());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  // Only foreground Transfers may open an offer. Existing health checks
  // already publish revisions, so this adds no network polling or timers.
  void _schedulePrompt() {
    if (_promptScheduled || !_canListen || _handlingOffer) return;
    final items = widget.connections.items;
    _prompts.retain(items.map((item) => item.client.fingerprint));
    if (!items.any((item) => item.online &&
        _prompts.shouldShow(item.client.fingerprint, item.transferOffer))) return;
    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _promptScheduled = false;
      if (!_canListen || _handlingOffer) return;
      for (final item in widget.connections.items) {
        if (!item.online || !_prompts.shouldShow(item.client.fingerprint, item.transferOffer)) continue;
        final revision = item.transferOffer;
        _prompts.claim(item.client.fingerprint, revision);
        unawaited(_run(() => _review(item.client, onlyOffer: true,
          automaticRevision: revision)));
        break;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _stopReceiver() {
    _receiverGeneration++;
    _handlingOffer = false;
    _nearbyDiscovery?.stop();
    _nearbyDiscovery = null;
    _ready.value = false;
    final receiver = _nearbyReceiver;
    _nearbyReceiver = null;
    if (receiver != null) unawaited(receiver.stop().catchError((Object _) {}));
  }

  Future<void> _startReceiver() async {
    if (!_canListen || _handlingOffer || _startingReceiver || _nearbyReceiver != null) return;
    _startingReceiver = true;
    final generation = _receiverGeneration;
    OfferReceiver? receiver;
    try {
      final addresses = await localAddresses(allowVpn: widget.settings.value.allowVpn);
      if (addresses.isEmpty || !_canListen || generation != _receiverGeneration) return;
      final identity = await IdentityStore.instance.load();
      if (!_canListen || generation != _receiverGeneration) return;
      receiver = await OfferReceiver.start(identity, approveNearby: (share) async {
        if (!_canListen || generation != _receiverGeneration || _handlingOffer) return false;
        _handlingOffer = true;
        _nearbyDiscovery?.stop();
        _nearbyDiscovery = null;
        _ready.value = false;
        final accepted = await approveFileOffer(context,
          deviceName: share.name, code: verificationCode(share.fingerprint),
        );
        if (generation != _receiverGeneration) return false;
        if (!accepted || !_active) {
          _handlingOffer = false;
          // Let the receiver finish writing the rejection before replacing it.
          Future<void>.delayed(const Duration(milliseconds: 300), () {
            if (mounted && generation == _receiverGeneration) {
              _stopReceiver();
              _syncReceiver();
            }
          });
          return false;
        }
        return true;
      });
      if (!_canListen || generation != _receiverGeneration) { await receiver.stop(); return; }
      _nearbyReceiver = receiver;
      final info = receiver.info(const []);
      final responder = await DiscoveryResponder.start(name: _myName,
        serverPort: info.port, fingerprint: info.fingerprint, listenPort: receiverDiscoveryPort);
      if (!_canListen || generation != _receiverGeneration || _nearbyReceiver != receiver) {
        responder.stop();
        if (_nearbyReceiver == receiver) _stopReceiver();
        return;
      }
      _nearbyDiscovery = responder;
      _ready.value = true;
      unawaited(receiver.offer.then((invite) async {
        if (!mounted || generation != _receiverGeneration || _nearbyReceiver != receiver) return;
        _handlingOffer = false;
        _stopReceiver();
        if (_active) await _run(() => _receiveInvite(invite));
        if (mounted) _syncReceiver();
      }));
    } catch (_) {
      if (_nearbyReceiver == receiver) _stopReceiver();
      else if (receiver != null) await receiver.stop();
    } finally {
      _startingReceiver = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.activeTab?.removeListener(_syncReceiver);
    widget.connections.removeListener(_schedulePrompt);
    widget.settings.removeListener(_syncReceiver);
    _receiverRetry?.cancel();
    _stopReceiver();
    _ready.dispose();
    _receiveRoute.dispose();
    super.dispose();
  }
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _stopReceiver();
    setState(() {
      _busy = true;
    });
    try {
      await action();
    } on RemoteException catch (e) {
      if (mounted && e is! PairingCancelled) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Could not receive files. Check the connection.',
            error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
            });
        _syncReceiver();
      }
    }
  }

  String get _myName => widget.settings.value.deviceName;

  void _showCode() {
    if (!_busy && !_receiveRoute.isPresent) {
      _stopReceiver();
      _receiveRoute.present([true, widget.settings.value.allowVpn, _myName]);
    }
  }

  Future<void> _scan() => _run(() async {
        final value = await scanCode(
          context,
          (value) => PairingInfo.tryParse(value) != null,
          purpose: ScanPurpose.receiveFiles,
        );
        if (value == null || !mounted) return;
        final invite = PairingInfo.tryParse(value);
        if (invite != null) await _receiveInvite(invite);
      });

  Future<void> _receiveInvite(PairingInfo invite) async {
    final client = await widget.connections.connect(invite.fingerprint, () => joinShare(invite, _myName), port: invite.port);
    await _review(client);
  }

  Future<void> _receiveConnected(Connection connection) => _run(() async {
    // Never create another session just to download from an existing one.
    final client = await widget.connections.connect(connection.client.fingerprint, () async {
      throw const RemoteException('Access was removed. Connect to this device again using Nearby.');
    });
    await _review(client, onlyOffer: true);
  });

  Future<void> _noIncomingRequest(RemoteClient client) async {
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const DialogHeading(icon: LucideIcons.download, title: 'No incoming request'),
      content: Text('Ask ${client.deviceName} to select files and send them to you.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ));
  }

  Future<void> _review(RemoteClient client, {bool onlyOffer = false, String? automaticRevision}) async {
      if (!mounted) return;
      await client.ping();
      widget.connections.refreshOfferState(client);
      final revision = client.transferOffer;
      final hasOffer = revision.isNotEmpty;
      if (!mounted) return;
      if (automaticRevision != null && (revision != automaticRevision || !_active || !_routeCurrent)) {
        if (revision == automaticRevision) _prompts.release(client.fingerprint, revision);
        return;
      }
      if (onlyOffer && !hasOffer) { await _noIncomingRequest(client); return; }
      final entries = hasOffer ? await client.listTransferFiles() : await client.list('');
      widget.connections.refreshOfferState(client);
      if (!mounted) return;
      if (automaticRevision != null && (!_active || !_routeCurrent)) {
        _prompts.release(client.fingerprint, revision);
        return;
      }
      if (hasOffer && client.transferOffer != revision) return;
      final files = entries.where((entry) => !entry.isDirectory).toList();
      final hasFolders = entries.any((entry) => entry.isDirectory);
      if (files.isEmpty && !hasFolders) {
        if (hasOffer && client.transferOffer == revision) {
          await _decide(client, revision, const []);
        }
        await _noIncomingRequest(client);
        return;
      }
      if (hasOffer) _prompts.claim(client.fingerprint, revision);
      final choice = await showDialog<_ReceiveDecision>(
        context: context,
        builder: (_) => _IncomingFilesDialog(
          sender: client.deviceName,
          files: files,
          hasFolders: hasFolders,
          downloadsAllowed: client.downloadsAllowed,
        ),
      );
      if (!mounted) return;
      if (choice == null) {
        if (hasOffer) await _decide(client, revision, const []);
        return;
      }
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
        // Never queue an accepted snapshot if the sender edited or withdrew it
        // while the dialog was open. Old transfer URLs are revoked server-side.
        if (hasOffer) {
          await client.ping();
          widget.connections.refreshOfferState(client);
          if (!mounted) return;
          if (client.transferOffer != revision) { await _noIncomingRequest(client); return; }
          final latest = await client.listTransferFiles();
          widget.connections.refreshOfferState(client);
          if (!mounted) return;
          if (client.transferOffer != revision || !choice.files.every((file) => latest.any((entry) =>
              entry.path == file.path && entry.size == file.size && entry.modified == file.modified))) {
            await _noIncomingRequest(client);
            return;
          }
        }
        final message = await widget.transfers.addAll(client, choice.files,
          beforeQueue: hasOffer ? (files) => _decide(client, revision, files.map((file) => file.path).toList()) : null,
        );
        if (mounted) showMessage(context, message);
      }
  }

  Future<void> _decide(RemoteClient client, String revision, List<String> paths) async {
    try {
      await client.decideTransferOffer(revision, paths);
    } finally {
      widget.connections.refreshOfferState(client);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      icon: LucideIcons.download,
      title: 'Receive files',
      children: [
        ListenableBuilder(
          listenable: widget.connections,
          builder: (context, _) {
            final devices = widget.connections.items;
            final online = devices.where((device) => device.online).toList();
            final pending = online.where((device) => device.client.transferOffer.isNotEmpty).toList();
            final candidates = pending.isNotEmpty ? pending : online;
            final kinds = candidates.map((device) => device.client.deviceKind).toSet();
            final sender = kinds.length == 1 ? kinds.single : DeviceKind.unknown;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                ReceiveFilesGraphic(sender: sender),
                if (devices.isNotEmpty)
                  TransferDeviceList(
                    children: [
                      for (final device in devices)
                        TransferDeviceRow(
                          name: device.client.deviceName,
                          status: !device.online ? 'Not reachable' : device.transferOffer.isNotEmpty ? 'Incoming files available' : 'Connected',
                          onTap: _busy ? null : () => _receiveConnected(device),
                        ),
                    ],
                  ),
                ValueListenableBuilder<bool>(
                  valueListenable: _ready,
                  builder: (context, ready, _) {
                    // Reviewing a request suspends broadcast discovery, but
                    // already authenticated online devices can still offer files.
                    final available = ready || online.isNotEmpty;
                    return OnlineDot(
                      online: available,
                      label: available ? 'Ready to receive' : _busy ? 'Connecting…' : 'Not discoverable',
                      alignment: MainAxisAlignment.center,
                    );
                  },
                ),
                TransferActionGrid(
                  children: [
                    BusyButton(
                      label: 'Show QR',
                      icon: LucideIcons.qrCode,
                      onPressed: _busy ? null : _showCode,
                    ),
                    if (Platform.isAndroid)
                      TransferOutlineButton(
                        label: 'Scan to receive',
                        icon: LucideIcons.scanLine,
                        onPressed: _busy ? null : _scan,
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
        contentPadding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        content: SizedBox(
          width: 408,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                ]),
              ),
              Flexible(
                child: EdgeScrollArea(builder: (context, controller) => ListView(
                  controller: controller,
                  primary: false,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    if (allowDownloads && files.isNotEmpty)
                      CheckboxListTile(
                        hoverColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        title: const Text('Select all'),
                        value: _selected.length == files.length,
                        onChanged: (all) => setState(() {
                          _selected.clear();
                          if (all == true) _selected.addAll(files.map((file) => file.path));
                        }),
                      ),
                    for (final file in files)
                      ListTile(
                        // The checkbox alone indicates selection; don't add
                        // a second visual highlight when the mouse moves over.
                        hoverColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        leading: Icon(fileIcon(file.name), color: theme.colorScheme.primary),
                        title: FileNameText(file.name),
                        subtitle: Text(formatBytes(file.size)),
                        trailing: allowDownloads ? Checkbox(
                          value: _selected.contains(file.path),
                          onChanged: (checked) => _setSelected(file, checked == true),
                        ) : null,
                        onTap: allowDownloads ? () => _setSelected(file, !_selected.contains(file.path)) : null,
                      ),
                    if (widget.hasFolders && allowDownloads)
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Text('Open folders to select files for download.')),
                  ],
                )),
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
