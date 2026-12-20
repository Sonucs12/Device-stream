import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../../controllers/ecosystem_controller.dart';
import '../../models/device_kind.dart';
import '../widgets/device_art.dart';
import '../../core/tls_identity.dart';
import '../../core/pairing_cancellation.dart';
import '../widgets/dialog_details.dart';
import '../widgets/listen_select.dart';
import '../widgets/nearby_list.dart';
import '../widgets/messages.dart';
import '../widgets/muted_text.dart';
import '../widgets/page_body.dart';
import '../../controllers/remote_control_controller.dart';
import 'trackpad_screen.dart';
import '../../controllers/screen_share_controller.dart';
import '../widgets/action_buttons.dart';
import '../widgets/screen_share_graphic.dart';
import '../widgets/screen_quality_button.dart';
import '../widgets/screenshot_grid.dart';
import '../widgets/section_card.dart';
import '../widgets/setting_switch.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/dialogs.dart';

class EcosystemScreen extends StatefulWidget {
  const EcosystemScreen({super.key, required this.controller});
  final EcosystemController controller;
  @override
  State<EcosystemScreen> createState() => _EcosystemScreenState();
}

class _EcosystemScreenState extends State<EcosystemScreen> {
  EcosystemController get controller => widget.controller;
  // Each card listens only to its own switch and to the data it shows.
  final _sent = {for (final kind in EcosystemKind.values) kind: ValueNotifier<bool>(false)};
  final _nearbyOpen = ValueNotifier<bool>(false);

  @override
  void dispose() {
    for (final notifier in _sent.values) { notifier.dispose(); }
    _nearbyOpen.dispose();
    super.dispose();
  }

  Future<void> _nearby() async {
    final c = controller;
    if (_nearbyOpen.value || !c.canPair) return;
    _nearbyOpen.value = true;
    try {
      final device = await showNearbyDialog(context,
        port: EcosystemController.nearbyPort,
        emptyMessage: 'Enable Ecosystem on the other device. Nearby devices appear automatically.',
      );
      if (!mounted || device == null || !c.canPair) return;
      final cancellation = PairingCancellation();
      final accepted = await withPairingVerification(context, deviceName: device.name,
        code: verificationCode(device.fingerprint),
        connect: () => c.connect(device, cancellation: cancellation),
        onCancel: () { cancellation.cancel(); c.disconnect(); });
      if (!accepted && mounted && !cancellation.cancelled) {
        showMessage(context, c.status ?? 'Device is no longer available. Try Nearby again.', error: true);
      }
    } finally {
      if (mounted) _nearbyOpen.value = false;
    }
  }

  List<EcosystemItem> _entries(EcosystemKind kind) => controller.items
      .where((item) => item.kind == kind && item.sent == _sent[kind]!.value).toList();

  /// One card: rebuilt only when its entries, status, connection or Sent/Received switch change.
  Widget _card<T>(EcosystemKind kind, T Function() select, Widget Function(BuildContext, T) builder,
      {bool Function(T, T)? equals}) => ListenSelect<T>(
    listenable: Listenable.merge([controller, _sent[kind]!]),
    select: select,
    equals: equals,
    builder: builder,
  );

  Widget _direction(EcosystemKind kind, bool sent) => SegmentedButton<bool>(
    showSelectedIcon: false,
    style: ButtonStyle(
      visualDensity: Platform.isAndroid
          ? const VisualDensity(horizontal: -2, vertical: -3)
          : VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11)),
    ),
    segments: const [
      ButtonSegment(value: true, label: Text('Sent')),
      ButtonSegment(value: false, label: Text('Received')),
    ],
    selected: {sent},
    onSelectionChanged: (value) => _sent[kind]!.value = value.first,
  );

  /// The Sent/Received switch, with an optional send button before it.
  Widget _header(EcosystemKind kind, bool sent, {Widget? action}) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [if (action != null) action, _direction(kind, sent)],
      );

  Widget _sendButton(String tooltip, IconData icon, VoidCallback onPressed) =>
      ValueListenableBuilder<bool>(
        valueListenable: controller.syncPausedListenable,
        builder: (context, paused, _) => IconButton.filledTonal(
          tooltip: tooltip,
          onPressed: paused ? null : onPressed,
          icon: Icon(icon, size: 20),
          visualDensity: VisualDensity.compact,
        ),
      );

  Future<void> _sendImage(BuildContext context) async {
    if (controller.syncPaused) return;
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      if (picked.isEmpty || controller.syncPaused) return;
      final selected = picked.single;
      final path = selected.path;
      if (path == null) return;
      final file = File(path);
      if (await file.length() > 8 * 1024 * 1024) {
        if (context.mounted) showMessage(context, 'Images must be 8 MB or smaller.', error: true);
        return;
      }
      await controller.sendScreenshot(selected.name, await file.readAsBytes(), automatic: false);
    } catch (_) {
      if (context.mounted) showMessage(context, 'Could not send image.', error: true);
    }
  }

  Future<void> _paste(BuildContext context) async {
    if (controller.syncPaused) return;
    if (!controller.connected) {
      showMessage(context, 'Connect a device first.', error: true);
      return;
    }
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (!context.mounted || controller.syncPaused) return;
      if (!controller.connected) {
        showMessage(context, 'Connect a device first.', error: true);
      } else if (text == null || text.trim().isEmpty) {
        showMessage(context, 'No text in clipboard. Copy some text first.');
      } else if (text.length > 16000) {
        showMessage(context, 'Clipboard text is too long to send (16,000 character limit).', error: true);
      } else if (!controller.sendText(text)) {
        showMessage(context, 'Could not send clipboard text. Try again.', error: true);
      }
    } catch (_) {
      if (context.mounted) showMessage(context, 'Could not read clipboard text.', error: true);
    }
  }

  Future<void> _copyImage(EcosystemItem item) async {
    try {
      await controller.copyImage(item);
      if (mounted) showMessage(context, 'Image copied to clipboard.');
    } catch (_) {
      if (mounted) showMessage(context, 'Could not copy image.', error: true);
    }
  }

  Future<void> _openImage(EcosystemItem item) async {
    try {
      if (await controller.openImage(item)) return;
    } catch (_) {}
    if (mounted) showMessage(context, 'No image viewer could open this screenshot.', error: true);
  }

  Future<void> _removeScreenshot(EcosystemItem item) async {
    final synced = controller.removeSentScreenshot(item);
    if (mounted && !synced) showMessage(context, 'Removed from local history. Original files are kept.');
  }

  Future<void> _save(EcosystemItem item) async {
    try {
      final saved = await controller.save(item);
      if (mounted) showMessage(context, 'Saved to ${saved.path}');
    } catch (_) {
      if (mounted) showMessage(context, 'Could not save image.', error: true);
    }
  }

  Future<void> _openLink(BuildContext context, String value) async {
    try {
      if (await controller.openLink(value)) return;
    } catch (_) {}
    if (context.mounted) showMessage(context, 'Could not open link.', error: true);
  }

  Widget _textList(EcosystemKind kind) => _card(
    kind,
    () => (entries: _entries(kind), connected: controller.connected, sent: _sent[kind]!.value),
    (context, view) => _textCard(context, kind, view.entries, view.connected, view.sent),
    equals: (a, b) => a.connected == b.connected && a.sent == b.sent && listEquals(a.entries, b.entries),
  );

  Widget _textCard(BuildContext context, EcosystemKind kind, List<EcosystemItem> entries,
      bool connected, bool sent) {
    final links = kind == EcosystemKind.link;
    return SectionCard(
      title: links ? 'Shared links' : 'Copied text',
      icon: links ? Icons.link : Icons.content_paste,
      trailing: _header(
        kind,
        sent,
        action: !links && connected
            ? _sendButton('Send clipboard', Icons.content_paste_go, () => _paste(context))
            : null,
      ),
      children: [
        if (entries.isEmpty) MutedText(links ? 'No shared links' : 'No copied text'),
        for (final item in entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item.value, maxLines: links ? 1 : 3, overflow: TextOverflow.ellipsis),
            subtitle: Text('${item.source} · ${TimeOfDay.fromDateTime(item.time).format(context)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (links) IconButton(tooltip: 'Open link', icon: const Icon(Icons.open_in_new),
                  onPressed: () => _openLink(context, item.value)),
              IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await controller.copyText(item.value);
                    if (context.mounted) showMessage(context, 'Copied to clipboard.');
                  }),
            ]),
          ),
      ],
    );
  }

  Widget _screenshots() => _card(
    EcosystemKind.screenshot,
    () => (entries: _entries(EcosystemKind.screenshot), connected: controller.connected,
        sent: _sent[EcosystemKind.screenshot]!.value, error: controller.screenshotStatus),
    (context, view) => _screenshotCard(context, view.entries, view.connected, view.sent, view.error),
    equals: (a, b) => a.connected == b.connected && a.sent == b.sent && a.error == b.error &&
        listEquals(a.entries, b.entries),
  );

  Widget _screenshotCard(BuildContext context, List<EcosystemItem> entries, bool connected,
      bool sent, String? error) {
    return SectionCard(
      title: 'Screenshots',
      icon: Icons.image_outlined,
      trailing: _header(
        EcosystemKind.screenshot,
        sent,
        action: connected
            ? _sendButton('Send image', Icons.add_photo_alternate_outlined,
                () => _sendImage(context))
            : null,
      ),
      children: [
        if (error != null)
          Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (entries.isEmpty)
          const MutedText('No screenshots yet')
        else
          ScreenshotGrid(
            items: entries,
            onSave: _save,
            onCopy: _copyImage,
            onOpen: _openImage,
            onRemove: _removeScreenshot,
          ),
      ],
    );
  }

  void _settings(BuildContext context) {
    showSettingsSheet(
      context,
      icon: Icons.settings_outlined,
      title: 'Ecosystem settings',
      children: (context) => [
        if (Platform.isAndroid || Platform.isWindows)
          ListenSelect<({bool value, bool enabled})>(listenable: controller,
            select: () => (value: controller.screenshotSyncSelected,
              enabled: controller.enabled && !controller.busy && !controller.screenshotBusy),
            builder: (_, state) => SettingSwitch(title: 'Auto-sync screenshots',
              value: state.value, onChanged: state.enabled ? controller.setScreenshotSync : null)),
        ListenSelect<({bool value, bool enabled})>(listenable: controller,
          select: () => (value: controller.clipboardSyncSelected, enabled: controller.enabled && !controller.busy),
          builder: (_, state) => SettingSwitch(title: 'Auto-sync copied text',
            value: state.value, onChanged: state.enabled ? controller.setClipboardSync : null)),
        SettingSwitch.listen(title: 'Copy received items to clipboard',
          description: 'Paste text, links and images directly in other apps.',
          listenable: controller, select: () => controller.copyReceived,
          onChanged: controller.setCopyReceived),
        SettingSwitch.listen(title: 'Automatically reconnect',
          listenable: controller, select: () => controller.autoReconnect,
          onChanged: controller.setAutoReconnect),
        const Divider(height: 16),
        ListenSelect<bool>(listenable: controller,
          select: () => controller.items.isNotEmpty || controller.sharedText != null,
          builder: (context, available) => ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Clear history'), enabled: available,
            onTap: available ? () => _clearHistory(context) : null,
          )),
      ],
    );
  }

  Future<void> _clearHistory(BuildContext context) async {
    if (await confirmDialog(context, title: 'Clear Ecosystem history?',
        message: 'Remove the local activity and cached screenshots. Saved files are kept.',
        action: 'Clear')) {
      await controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(title: 'Ecosystem', maxWidth: 860, children: [
    _devices(),
    _screenShare(),
    PageCardGroup(children: [
      _textList(EcosystemKind.text),
      _screenshots(),
      _textList(EcosystemKind.link),
    ]),
  ]);

  /// Only this card listens to the screen-sharing state and connection.
  Widget _screenShare() {
    final screen = controller.screen;
    return ListenSelect(
      listenable: Listenable.merge([controller, screen.state, screen.prompt, controller.control.state,
        controller.syncPausedListenable, controller.peerKindListenable, controller.peerCanShareListenable]),
      select: () => (
        connected: controller.connected,
        state: screen.state.value,
        pending: screen.prompt.value != null,
        paused: controller.syncPaused,
        peerKind: controller.peerKindListenable.value,
        peerCanShare: controller.peerCanShareListenable.value,
        remoteSource: screen.viewingRemote,
        control: controller.control.state.value,
      ),
      builder: (context, v) {
        if (!v.connected) return const SizedBox.shrink();
        final sharing = v.state == ScreenShareState.sharing;
        final viewing = v.state == ScreenShareState.viewing;
        final waiting = v.state == ScreenShareState.waiting || v.state == ScreenShareState.starting;
        final idle = v.state == ScreenShareState.idle;
        final other = switch (v.peerKind) {
          DeviceKind.phone => 'phone', DeviceKind.computer => 'PC', _ => 'other device',
        };
        final text = v.paused ? 'Resume sync to share a screen.'
          : v.control == RemoteControlState.controlled ? 'Your $other is controlling this device.'
          : v.control == RemoteControlState.controlling ? 'Controlling the $other.'
          : sharing ? 'Sharing your screen with $other.'
          : viewing ? 'Viewing $other screen.'
          : v.state == ScreenShareState.starting ? 'Starting screen capture…'
          : waiting ? 'Waiting for $other to allow…'
          : v.pending ? 'Screen-sharing request received.'
          : screen.canShare && v.peerCanShare ? 'Share or view the connected screen.'
          : screen.canShare ? 'Share your screen.'
          : v.peerCanShare ? 'View the connected screen.' : 'Screen capture is not supported by this device.';
        return SectionCard(
          icon: Icons.screen_share_outlined,
          title: 'Screen sharing',
          compactTrailing: true,
          trailing: ScreenQualityButton(controller: screen),
          children: [
            ScreenShareGraphic(
              source: DeviceKind.local, viewer: v.peerKind,
              reverse: v.remoteSource,
              bidirectional: idle && screen.canShare && v.peerCanShare,
              active: sharing || viewing,
            ),
            MutedText(text, textAlign: TextAlign.center),
            if (!v.paused) ActionButtons(windowsRow: true, children: [
              if (sharing || waiting || viewing)
                FilledButton.tonal(onPressed: screen.stop, child: Text(waiting ? 'Cancel' : 'Stop'))
              else ...[
                if (screen.canShare)
                  FilledButton.icon(onPressed: v.pending ? null : () async {
                      if (Platform.isWindows) {
                        final peer = controller.peer;
                        final allowed = await confirmDialog(context, title: 'Share your screen?',
                          message: 'Everything visible on your primary display may be shared with the connected device.', action: 'Share');
                        if (!allowed || !context.mounted || !controller.connected ||
                            controller.peer != peer || controller.syncPaused) return;
                      }
                      screen.offer();
                    },
                    icon: const Icon(Icons.screen_share_outlined), label: const Text('Share my screen')),
                if (v.peerCanShare)
                  OutlinedButton.icon(onPressed: v.pending ? null : screen.requestView,
                    icon: const Icon(Icons.cast_connected), label: Text('View $other screen')),
                if (Platform.isAndroid && v.peerKind == DeviceKind.computer && v.control == RemoteControlState.off)
                  OutlinedButton.icon(
                    onPressed: v.pending ? null : () => openTrackpad(
                      context, controller.control, controller.peer ?? 'PC',
                      speed: controller.pointerSpeed, onSpeedChanged: controller.setPointerSpeed,
                    ),
                    icon: const Icon(Icons.touch_app_outlined), label: const Text('Use phone as trackpad')),
              ],
            ]),
          ],
        );
      },
    );
  }

  Widget _devices() => ListenSelect(
    listenable: Listenable.merge([controller, _nearbyOpen]),
    select: () => (
      connected: controller.connected,
      reconnecting: controller.reconnecting,
      enabled: controller.enabled,
      busy: controller.busy,
      canPair: controller.canPair,
      peer: controller.peer,
      status: controller.status,
      sharedText: controller.sharedText,
      nearbyOpen: _nearbyOpen.value,
    ),
    builder: (context, v) {
      final c = controller;
      final theme = Theme.of(context);
      return SectionCard(icon: Icons.devices, title: 'Your devices',
        trailing: IconButton(tooltip: 'Ecosystem settings', onPressed: () => _settings(context), icon: const Icon(Icons.settings_outlined)),
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: c.syncPausedListenable,
            builder: (context, paused, _) => ValueListenableBuilder<DeviceKind>(
              valueListenable: c.peerKindListenable,
              builder: (context, peer, _) => _DeviceGraphic(
                connected: v.connected, paused: paused,
                local: DeviceKind.local, peer: peer,
              ),
            ),
          ),
          Center(child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
            Icon(v.connected ? Icons.check_circle : Icons.circle_outlined, size: 16,
              color: v.connected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant),
            Flexible(child: Text(v.connected ? 'Connected · ${v.peer}' :
              v.reconnecting ? 'Reconnecting · ${v.peer}' : v.enabled ? 'Ready to connect' : 'Not connected')),
          ])),
          if (v.status != null) Text(v.status!, textAlign: TextAlign.center),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            if (!v.enabled) FilledButton(onPressed: v.busy ? null : c.enable, child: const Text('Enable Ecosystem'))
            else ...[
              if (v.connected) OutlinedButton(onPressed: c.disconnect, child: const Text('Disconnect'))
              else OutlinedButton.icon(onPressed: v.nearbyOpen || !v.canPair ? null : _nearby, icon: const Icon(Icons.radar), label: const Text('Nearby')),
              if (v.reconnecting && !v.busy)
                TextButton(onPressed: c.disconnect, child: const Text('Cancel reconnect')),
              if (v.connected)
                ValueListenableBuilder<bool>(
                  valueListenable: c.syncPausedListenable,
                  builder: (context, paused, _) => OutlinedButton(
                    key: const ValueKey('ecosystem-sync-toggle'),
                    onPressed: c.toggleSync,
                    child: Text(paused ? 'Resume sync' : 'Pause sync'),
                  ),
                )
              else
                OutlinedButton(onPressed: c.disable, child: const Text('Turn off')),
            ],
          ]),
          if (v.sharedText != null) ListTile(title: Text(v.sharedText!, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: const Text('Shared from Android'), trailing: ValueListenableBuilder<bool>(
              valueListenable: c.syncPausedListenable,
              builder: (context, paused, _) => FilledButton.tonal(
                onPressed: v.connected && !paused ? () => c.sendText(v.sharedText!) : null,
                child: const Text('Send')))),
        ]);
    },
  );
}

class _DeviceGraphic extends StatelessWidget {
  const _DeviceGraphic({required this.connected, required this.paused, required this.local, required this.peer});
  final DeviceKind local, peer;
  final bool connected;
  final bool paused;
  @override
  Widget build(BuildContext context) => Semantics(
    label: !connected ? 'Devices not connected' : paused ? 'Synchronization paused' : 'Synchronization active',
    child: RepaintBoundary(
      child: SizedBox(height: 124, child: CustomPaint(
        key: const ValueKey('ecosystem-device-graphic'),
        painter: _DevicePainter(Theme.of(context).colorScheme, connected, paused, local, peer),
        size: const Size(double.infinity, 124),
      )),
    ),
  );
}

class _DevicePainter extends CustomPainter {
  const _DevicePainter(this.colors, this.connected, this.paused, this.local, this.peer);
  final DeviceKind local, peer;
  final ColorScheme colors;
  final bool connected;
  final bool paused;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 320).clamp(0.0, 1.3).toDouble();
    canvas.save();
    canvas.translate((size.width - 320 * scale) / 2, (size.height - 100 * scale) / 2);
    canvas.scale(scale);
    final edge = Paint()..color = connected ? colors.primary : colors.outline;
    paintDevice(canvas, const Offset(61, 48), local,
      edge: edge.color, shell: colors.surfaceContainerHighest, screen: colors.primaryContainer);
    paintDevice(canvas, const Offset(259, 48), peer,
      edge: edge.color, shell: colors.surfaceContainerHighest, screen: colors.primaryContainer);
    final line = Paint()..color = edge.color..strokeWidth = 2..strokeCap = StrokeCap.round;
    for (var x = 121.0; x < 200; x += 9) { canvas.drawLine(Offset(x, 48), Offset(x + 4, 48), line); }
    canvas.drawCircle(const Offset(160, 48), 15, edge);
    if (connected) {
      final tick = Paint()..color = colors.onPrimary..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
      if (paused) {
        canvas.drawLine(const Offset(156, 42), const Offset(156, 54), tick);
        canvas.drawLine(const Offset(164, 42), const Offset(164, 54), tick);
      } else {
        canvas.drawPath(Path()..moveTo(153, 48)..lineTo(158, 53)..lineTo(167, 43), tick);
      }
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _DevicePainter oldDelegate) => oldDelegate.connected != connected || oldDelegate.paused != paused || oldDelegate.colors != colors || oldDelegate.local != local || oldDelegate.peer != peer;
}
