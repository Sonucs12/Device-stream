import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../../controllers/ecosystem_controller.dart';
import '../../core/tls_identity.dart';
import '../../core/pairing_cancellation.dart';
import '../widgets/dialog_details.dart';
import '../widgets/nearby_list.dart';
import '../widgets/messages.dart';
import '../widgets/muted_text.dart';
import '../widgets/page_body.dart';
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
  final _sent = <EcosystemKind, bool>{};
  bool _nearbyOpen = false;

  Future<void> _nearby() async {
    final c = controller;
    if (_nearbyOpen || !c.canPair) return;
    setState(() => _nearbyOpen = true);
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
      if (mounted) setState(() => _nearbyOpen = false);
    }
  }

  List<EcosystemItem> _entries(EcosystemKind kind) => controller.items
      .where((item) => item.kind == kind && item.sent == (_sent[kind] ?? false)).toList();

  Widget _direction(EcosystemKind kind) => SegmentedButton<bool>(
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
    selected: {_sent[kind] ?? false},
    onSelectionChanged: (value) => setState(() => _sent[kind] = value.first),
  );

  /// The Sent/Received switch, with an optional send button before it.
  Widget _header(EcosystemKind kind, {Widget? action}) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [if (action != null) action, _direction(kind)],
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

  Widget _textList(BuildContext context, EcosystemKind kind) {
    final entries = _entries(kind);
    final links = kind == EcosystemKind.link;
    return SectionCard(
      title: links ? 'Shared links' : 'Copied text',
      icon: links ? Icons.link : Icons.content_paste,
      trailing: _header(
        kind,
        action: !links && controller.connected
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

  Widget _screenshots(BuildContext context) {
    final entries = _entries(EcosystemKind.screenshot);
    final error = controller.screenshotStatus;
    return SectionCard(
      title: 'Screenshots',
      icon: Icons.image_outlined,
      trailing: _header(
        EcosystemKind.screenshot,
        action: controller.connected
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
      listenable: controller,
      children: (context) => [
        if (Platform.isAndroid || Platform.isWindows)
          SettingSwitch(
            title: 'Auto-sync screenshots',
            value: controller.screenshotSyncSelected,
            onChanged: controller.enabled && !controller.busy && !controller.screenshotBusy
                ? controller.setScreenshotSync : null,
          ),
        SettingSwitch(
          title: 'Auto-sync copied text',
          value: controller.clipboardSyncSelected,
          onChanged: controller.enabled && !controller.busy ? controller.setClipboardSync : null,
        ),
        SettingSwitch(
          title: 'Copy received items to clipboard',
          description: 'Paste text, links and images directly in other apps.',
          value: controller.copyReceived,
          onChanged: controller.setCopyReceived,
        ),
        SettingSwitch(
          title: 'Automatically reconnect',
          value: controller.autoReconnect,
          onChanged: controller.setAutoReconnect,
        ),
        const Divider(height: 16),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Clear history'),
          enabled: controller.items.isNotEmpty || controller.sharedText != null,
          onTap: () => _clearHistory(context),
        ),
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
  Widget build(BuildContext context) => ListenableBuilder(listenable: controller, builder: (context, _) {
    final c = controller;
    final theme = Theme.of(context);
    return PageBody(title: 'Ecosystem', maxWidth: 860, children: [
      SectionCard(icon: Icons.devices, title: 'Your devices',
        trailing: IconButton(tooltip: 'Ecosystem settings', onPressed: () => _settings(context), icon: const Icon(Icons.settings_outlined)),
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: c.syncPausedListenable,
            builder: (context, paused, _) => _DeviceGraphic(
              connected: c.connected, paused: paused,
            ),
          ),
          Center(child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
            Icon(c.connected ? Icons.check_circle : Icons.circle_outlined, size: 16,
              color: c.connected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant),
            Flexible(child: Text(c.connected ? 'Connected · ${c.peer}' :
              c.reconnecting ? 'Reconnecting · ${c.peer}' : c.enabled ? 'Ready to connect' : 'Not connected')),
          ])),
          if (c.status != null) Text(c.status!, textAlign: TextAlign.center),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            if (!c.enabled) FilledButton(onPressed: c.busy ? null : c.enable, child: const Text('Enable Ecosystem'))
            else ...[
              if (c.connected) OutlinedButton(onPressed: c.disconnect, child: const Text('Disconnect'))
              else OutlinedButton.icon(onPressed: _nearbyOpen || !c.canPair ? null : _nearby, icon: const Icon(Icons.radar), label: const Text('Nearby')),
              if (c.reconnecting && !c.busy)
                TextButton(onPressed: c.disconnect, child: const Text('Cancel reconnect')),
              if (c.connected)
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
          if (c.sharedText != null) ListTile(title: Text(c.sharedText!, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: const Text('Shared from Android'), trailing: ValueListenableBuilder<bool>(
              valueListenable: c.syncPausedListenable,
              builder: (context, paused, _) => FilledButton.tonal(
                onPressed: c.connected && !paused ? () => c.sendText(c.sharedText!) : null,
                child: const Text('Send')))),
        ]),
      PageCardGroup(children: [
        _textList(context, EcosystemKind.text),
        _screenshots(context),
        _textList(context, EcosystemKind.link),
      ]),
    ]);
  });
}

class _DeviceGraphic extends StatelessWidget {
  const _DeviceGraphic({required this.connected, required this.paused});
  final bool connected;
  final bool paused;
  @override
  Widget build(BuildContext context) => Semantics(
    label: !connected ? 'Devices not connected' : paused ? 'Synchronization paused' : 'Synchronization active',
    child: RepaintBoundary(
      child: SizedBox(height: 124, child: CustomPaint(
        key: const ValueKey('ecosystem-device-graphic'),
        painter: _DevicePainter(Theme.of(context).colorScheme, connected, paused),
        size: const Size(double.infinity, 124),
      )),
    ),
  );
}

class _DevicePainter extends CustomPainter {
  const _DevicePainter(this.colors, this.connected, this.paused);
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
    final surface = Paint()..color = colors.surfaceContainerHighest;
    final screen = Paint()..color = colors.primaryContainer;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(25, 7, 43, 83), const Radius.circular(8)), edge);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 10, 37, 77), const Radius.circular(6)), surface);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(32, 17, 29, 62), const Radius.circular(3)), screen);
    canvas.drawCircle(const Offset(46, 13), 1.5, edge);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(217, 16, 87, 59), const Radius.circular(5)), edge);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(220, 19, 81, 53), const Radius.circular(3)), screen);
    final stand = Path()..moveTo(217, 75)..lineTo(205, 84)..lineTo(316, 84)..lineTo(304, 75)..close();
    canvas.drawPath(stand, edge);
    final line = Paint()..color = edge.color..strokeWidth = 2..strokeCap = StrokeCap.round;
    for (var x = 78.0; x < 208; x += 9) { canvas.drawLine(Offset(x, 48), Offset(x + 4, 48), line); }
    canvas.drawCircle(const Offset(143, 48), 15, edge);
    if (connected) {
      final tick = Paint()..color = colors.onPrimary..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
      if (paused) {
        canvas.drawLine(const Offset(139, 42), const Offset(139, 54), tick);
        canvas.drawLine(const Offset(147, 42), const Offset(147, 54), tick);
      } else {
        canvas.drawPath(Path()..moveTo(136, 48)..lineTo(141, 53)..lineTo(150, 43), tick);
      }
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _DevicePainter oldDelegate) => oldDelegate.connected != connected || oldDelegate.paused != paused || oldDelegate.colors != colors;
}
