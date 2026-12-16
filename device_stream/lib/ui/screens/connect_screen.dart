import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/connections_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/tls_identity.dart';
import '../../core/offer_prompt_gate.dart';
import '../../models/nearby_device.dart';
import '../../models/pairing_info.dart';
import '../../models/receive_info.dart';
import '../../services/android_bridge.dart';
import '../../services/identity_store.dart';
import '../navigation.dart';
import '../../services/pairing_service.dart';
import '../../services/storage_service.dart';
import '../widgets/action_buttons.dart';
import '../widgets/dialog_details.dart';
import '../widgets/app_text_field.dart';
import '../widgets/busy_button.dart';
import '../widgets/nearby_list.dart';
import '../widgets/messages.dart';
import '../widgets/options_sheet.dart';
import '../widgets/page_body.dart';
import '../widgets/receive_dialog.dart';
import '../widgets/section_card.dart';
import '../widgets/viewing_list.dart';
import '../widgets/incoming_transfers.dart';
import '../widgets/watch_invitation_listener.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({
    super.key,
    required this.transfers,
    required this.settings,
    required this.host,
    required this.connections,
    this.activeTab,
  });

  final TransferController transfers;
  final SettingsController settings;
  final HostController host;
  final ConnectionsController connections;
  final ValueNotifier<bool>? activeTab;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> with RestorationMixin, WidgetsBindingObserver {
  late final _receiveRoute = RestorableRouteFuture<PairingInfo>(
    onPresent: (navigator, arguments) => navigator.restorablePush(ReceiveDialog.route, arguments: arguments),
    onComplete: (invite) {
      if (invite != null && mounted) unawaited(_open('receive', () => _joinInvite(invite)));
    },
  );

  @override
  String get restorationId => 'watch_receive';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_receiveRoute, 'receive_qr');
  }
  final _link = TextEditingController();
  /// What is being connected: "scan", "link", "receive" or a nearby device's
  /// fingerprint. Its button shows the spinner.
  String? _connecting;
  bool get _busy => _connecting != null;
  final _sharePrompts = OfferPromptGate();
  bool _promptScheduled = false;
  bool _routeCurrent = false;
  bool get _canPrompt => mounted && !_busy && _routeCurrent &&
      !_receiveRoute.isPresent && (widget.activeTab?.value ?? true) &&
      (WidgetsBinding.instance.lifecycleState == null ||
       WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.connections.addListener(_scheduleSharePrompt);
    widget.activeTab?.addListener(_scheduleSharePrompt);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _scheduleSharePrompt();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _scheduleSharePrompt();

  void _scheduleSharePrompt() {
    if (!_canPrompt || _promptScheduled) return;
    final items = widget.connections.items;
    _sharePrompts.retain(items.map((item) => item.client.fingerprint));
    if (!items.any((item) => item.online && _sharePrompts.shouldShow(item.client.fingerprint, item.shareRequest))) return;
    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _promptScheduled = false;
      if (!_canPrompt) return;
      for (final item in widget.connections.items) {
        if (!item.online || !_sharePrompts.claim(item.client.fingerprint, item.shareRequest)) continue;
        unawaited(_open(item.client.fingerprint, () async => item.client));
        break;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.connections.removeListener(_scheduleSharePrompt);
    widget.activeTab?.removeListener(_scheduleSharePrompt);
    _receiveRoute.dispose();
    _link.dispose();
    super.dispose();
  }

  String get _myName => widget.settings.value.deviceName;

  /// One scanner for both kinds of code: watch another device, or send this
  /// phone's files to a computer that is showing a code.
  Future<void> _scan() async {
    final value = await scanCode(
      context,
      (v) =>
          PairingInfo.tryParse(v) != null || ReceiveInfo.tryParse(v) != null,
    );
    if (value == null || !mounted) return;
    final receiver = ReceiveInfo.tryParse(value);
    if (receiver != null) {
      setState(() => _connecting = 'scan');
      try {
        await _sendMyFiles(receiver);
      } finally {
        if (mounted) setState(() => _connecting = null);
      }
    } else {
      _link.text = value;
      await _connect('scan');
    }
  }

  Future<void> _sendMyFiles(ReceiveInfo receiver) async {
    final host = widget.host;
    if (IdentityStore.instance.isOwnFingerprint(receiver.fingerprint)) {
      if (mounted) showMessage(context, 'You cannot send files to this device itself.', error: true);
      return;
    }
    if (!host.isSharing) {
      final everything = await showOptions<bool>(
        context,
        title: 'What should the computer see?',
        options: const [
          Option(false, 'One folder', icon: Icons.folder),
          Option(
            true,
            'All phone files (view and download only)',
            icon: Icons.phone_android,
          ),
        ],
      );
      if (everything == null) return;
      await host.start(
        everything
            ? () async => phoneStorageRoot
            : FilePicker.getDirectoryPath,
      );
    }
    final message = host.isSharing
        ? await host.sendTo(receiver)
        : host.error ?? 'Sharing was not started.';
    if (mounted) showMessage(context, message);
  }

  Future<void> _connect([String key = 'link']) async {
    final invite = PairingInfo.tryParse(_link.text);
    if (invite == null) {
      showMessage(context, 'That is not a valid pairing link.', error: true);
      return;
    }
    await _open(key, () => _joinInvite(invite));
  }

  Future<RemoteClient> _joinInvite(PairingInfo invite) =>
      widget.connections.connect(invite.fingerprint, () => joinShare(invite, _myName), port: invite.port);

  Future<void> _openNearby(NearbyDevice device) async {
    if (_busy) return;
    await _open(
      device.fingerprint,
      () => widget.connections.connect(device.fingerprint, () {
        if (!mounted) throw const RemoteException('Connection closed.');
        final cancellation = PairingCancellation();
        return withPairingVerification(context, deviceName: device.name,
          code: verificationCode(device.fingerprint),
          connect: () => requestShare(device, _myName, cancellation: cancellation),
          onCancel: cancellation.cancel);
      }, port: device.port),
    );
  }

  Future<void> _browse(RemoteClient client) => openBrowser(
        context,
        client: client,
        transfers: widget.transfers,
        connections: widget.connections,
      );

  void _showReceiveCode() {
    if (!_busy && !_receiveRoute.isPresent) {
      _receiveRoute.present([false, widget.settings.value.allowVpn]);
    }
  }

  Future<void> _open(
    String key,
    Future<RemoteClient> Function() connect,
  ) async {
    if (_busy) return;
    setState(() {
      _connecting = key;
    });
    try {
      final client = await connect();
      if (!mounted) {
        if (!widget.connections.contains(client)) client.close();
        return;
      }
      await AndroidBridge.requestNotifications();
      if (mounted) {
        _sharePrompts.claim(client.fingerprint, client.shareRequest);
        await _browse(client);
      }
    } on RemoteException catch (e) {
      if (!mounted) return;
      if (e is! PairingCancelled) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) {
        setState(() => _connecting = null);
        _scheduleSharePrompt();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.connections, widget.transfers]),
      builder: (context, _) => PageBody(
      title: 'Watch',
      children: [
        if (widget.transfers.itemsFor(direct: false).isNotEmpty)
          IncomingTransfers(transfers: widget.transfers, direct: false),
        if (widget.connections.items.isNotEmpty)
          ViewingList(connections: widget.connections, transfers: widget.transfers,
            onOpen: (client) => _open(client.fingerprint, () async => client)),
        PageCardGroup(children: [
        if (_busy) const Text('Connecting…'),
        SectionCard(
          icon: Icons.radar,
          title: 'Nearby devices',
          children: [
            WatchInvitationListener(
              settings: widget.settings,
              enabled: !_busy && !_receiveRoute.isPresent,
              activeTab: widget.activeTab,
              onInvite: (invite) => _open('share-invite', () => _joinInvite(invite)),
              child: NearbyList(
                connections: widget.connections,
                activeTab: widget.activeTab,
                connecting: _connecting,
                onSelected: _openNearby,
              ),
            ),
          ],
        ),
        SectionCard(
          icon: Icons.qr_code_2,
          title: 'Pair with a code',
          children: [
            ActionButtons(
              children: [
                if (Platform.isAndroid)
                  BusyButton(
                    label: 'Scan QR code',
                    busyLabel: 'Connecting…',
                    icon: Icons.qr_code_scanner,
                    busy: _connecting == 'scan',
                    // Only [_connecting] shows the spinner, not the camera.
                    onPressed: _busy ? null : () => unawaited(_scan()),
                  ),
                BusyButton(
                  kind: ButtonKind.outlined,
                  label: 'Show QR for a phone to scan',
                  busyLabel: 'Connecting…',
                  icon: Icons.qr_code_2,
                  busy: _connecting == 'receive',
                  onPressed:
                      _busy ? null : _showReceiveCode,
                ),
              ],
            ),
            // The link and its button form a second group, set apart from the
            // QR code buttons.
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  AppTextField(
                    controller: _link,
                    label: 'Pairing link',
                    onSubmitted: (_) => _connect(),
                  ),
                  ActionButtons(
                    children: [
                      BusyButton(
                        kind: ButtonKind.tonal,
                        label: 'Connect with link',
                        busyLabel: 'Connecting…',
                        busy: _connecting == 'link',
                        onPressed:
                            _busy ? null : () => unawaited(_connect()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        ]),
      ],
    ),
    );
  }
}
