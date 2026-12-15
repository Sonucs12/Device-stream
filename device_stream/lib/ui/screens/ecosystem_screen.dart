import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/ecosystem_controller.dart';
import '../../core/formatters.dart';
import '../../core/tls_identity.dart';
import '../widgets/dialog_details.dart';
import '../../services/image_clipboard.dart';
import '../widgets/file_name_text.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/dialogs.dart';

class EcosystemScreen extends StatelessWidget {
  const EcosystemScreen({super.key, required this.controller});
  final EcosystemController controller;

  Future<void> _paste(BuildContext context) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!context.mounted) return;
    if (text == null || !controller.sendText(text)) {
      showMessage(context, 'Connect a device and copy some text first.', error: true);
    }
  }

  Future<void> _copyImage(BuildContext context, EcosystemItem item) async {
    try {
      await copyImageToWindowsClipboard(item.file!);
      if (context.mounted) showMessage(context, 'Image copied to clipboard.');
    } catch (_) {
      if (context.mounted) showMessage(context, 'Could not copy image.', error: true);
    }
  }

  Future<void> _save(BuildContext context, EcosystemItem item) async {
    try {
      final saved = await controller.save(item);
      if (context.mounted) showMessage(context, 'Saved to ${saved.path}');
    } catch (_) {
      if (context.mounted) showMessage(context, 'Could not save image.', error: true);
    }
  }

  Future<void> _openLink(BuildContext context, String value) async {
    try {
      if (await controller.openLink(value)) return;
    } catch (_) {}
    if (context.mounted) showMessage(context, 'Could not open link.', error: true);
  }

  void _preview(BuildContext context, EcosystemItem item) {
    showDialog<void>(context: context, builder: (context) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800, maxHeight: 650),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(12), child: Row(children: [
            Expanded(child: FileNameText(item.value)),
            if (Platform.isWindows)
              IconButton(onPressed: () => _copyImage(context, item), icon: const Icon(Icons.copy), tooltip: 'Copy image'),
            IconButton(onPressed: () => _save(context, item), icon: const Icon(Icons.download), tooltip: 'Save'),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close), tooltip: 'Close'),
          ])),
          Flexible(child: InteractiveViewer(child: Image.file(item.file!,
            errorBuilder: (_, _, _) => const Text('Image unavailable')))),
        ]),
      ),
    ));
  }

  Widget _textList(BuildContext context, EcosystemKind kind) {
    final entries = controller.items.where((x) => x.kind == kind).toList();
    final links = kind == EcosystemKind.link;
    return SectionCard(
      title: '${links ? 'Shared links' : 'Copied text'} (${entries.length})',
      icon: links ? Icons.link : Icons.content_paste,
      trailing: !links && controller.connected
          ? IconButton(tooltip: 'Send clipboard', icon: const Icon(Icons.content_paste),
              onPressed: () => _paste(context))
          : null,
      children: [
        if (!links) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Auto-sync copied text'),
            subtitle: Text(Platform.isAndroid
                ? 'Sync when DeviceStream is in focus.'
                : 'Sync new text copied on Windows.'),
            value: controller.clipboardSync,
            onChanged: controller.enabled ? controller.setClipboardSync : null,
          ),
          if (Platform.isAndroid && controller.clipboardSync)
            const Text('Text copied in other apps is detected when you return here.'),
        ],
        if (entries.isEmpty) Text(links ? 'No shared links' : 'No copied text'),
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
    final entries = controller.items.where((x) => x.kind == EcosystemKind.screenshot).toList();
    return SectionCard(title: 'Screenshots (${entries.length})', icon: Icons.image_outlined, children: [
      if (Platform.isAndroid) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Auto-sync screenshots'),
          subtitle: Text(controller.screenshotBusy ? 'Checking photo permission…'
              : 'Send new screenshots while connected.'),
          value: controller.screenshots,
          onChanged: controller.enabled && !controller.screenshotBusy
              ? controller.setScreenshotSync : null,
        ),
        if (controller.screenshotStatus != null)
          Text(controller.screenshotStatus!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
      if (entries.isEmpty) const Text('No screenshots yet'),
      if (entries.isNotEmpty) LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 ? 3 : constraints.maxWidth >= 300 ? 2 : 1;
        return GridView.builder(
          shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns, mainAxisExtent: 240, crossAxisSpacing: 8, mainAxisSpacing: 8),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final item = entries[index];
            return Card(
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: InkWell(onTap: () => _preview(context, item),
                  child: Image.file(item.file!, fit: BoxFit.contain, cacheWidth: 360,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image)))),
                Padding(padding: const EdgeInsets.fromLTRB(8, 5, 8, 0),
                  child: FileNameText(item.value)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text('${item.source} · ${formatBytes(item.size)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (Platform.isWindows) IconButton(tooltip: 'Copy image', icon: const Icon(Icons.copy), onPressed: () => _copyImage(context, item)),
                  IconButton(tooltip: 'Open image', icon: const Icon(Icons.open_in_full), onPressed: () => _preview(context, item)),
                  IconButton(tooltip: 'Save image', icon: const Icon(Icons.download), onPressed: () => _save(context, item)),
                ]),
              ]),
            );
          },
        );
      }),
    ]);
  }

  void _settings(BuildContext context) {
    showModalBottomSheet<void>(context: context, showDragHandle: true, useSafeArea: true,
      builder: (context) => ListenableBuilder(listenable: controller, builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Ecosystem settings', style: Theme.of(context).textTheme.titleLarge),
          if (Platform.isAndroid) SwitchListTile(title: const Text('Auto-sync screenshots'),
            subtitle: const Text('Only new screenshots, while a trusted device is connected.'),
            value: controller.screenshots, onChanged: controller.enabled ? controller.setScreenshotSync : null),
          SwitchListTile(title: const Text('Sync copied text'),
            subtitle: Text(Platform.isAndroid ? 'Detect new text when the app regains focus. Use Share for immediate sending from other apps.' : 'Watch for new clipboard text and links.'),
            value: controller.clipboardSync, onChanged: controller.enabled ? controller.setClipboardSync : null),
          SwitchListTile(title: const Text('Automatically reconnect'), value: controller.autoReconnect,
            onChanged: controller.setAutoReconnect),
          ListTile(title: const Text('Clear history'), leading: const Icon(Icons.delete_outline),
            onTap: () async {
              if (await confirmDialog(context, title: 'Clear Ecosystem history?', message: 'Remove the local activity and cached screenshots. Saved files are kept.', action: 'Clear')) {
                await controller.clear();
              }
            }),
        ]),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: controller, builder: (context, _) {
    final c = controller;
    final theme = Theme.of(context);
    return PageBody(title: 'Ecosystem', maxWidth: 860, children: [
      SectionCard(icon: Icons.devices, title: 'Your devices',
        trailing: IconButton(tooltip: 'Ecosystem settings', onPressed: () => _settings(context), icon: const Icon(Icons.settings_outlined)),
        children: [
          _DeviceGraphic(connected: c.connected),
          Center(child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
            Icon(c.connected ? Icons.check_circle : Icons.circle_outlined, size: 16,
              color: c.connected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant),
            Flexible(child: Text(c.connected ? 'Connected · ${c.peer}' :
              c.paired ? 'Reconnecting · ${c.peer}' : c.enabled ? 'Ready to connect' : 'Not connected')),
          ])),
          if (c.status != null) Text(c.status!, textAlign: TextAlign.center),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            if (!c.enabled) FilledButton(onPressed: c.busy ? null : c.enable, child: const Text('Enable Ecosystem'))
            else ...[
              if (c.paired) OutlinedButton(onPressed: c.disconnect, child: const Text('Disconnect'))
              else OutlinedButton.icon(onPressed: c.scanning || c.busy ? null : c.search, icon: const Icon(Icons.radar), label: const Text('Nearby')),
              OutlinedButton(onPressed: c.disable, child: const Text('Pause sync')),
            ],
          ]),
          if (c.enabled && !c.paired && c.pendingPeer == null) ...[
            if (c.scanning) const LinearProgressIndicator(),
            for (final device in c.nearby)
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.devices_other),
                title: FileNameText(device.name), trailing: FilledButton.tonal(
                  onPressed: c.busy ? null : () => withPairingVerification(
                    context, deviceName: device.name, code: verificationCode(device.fingerprint),
                    connect: () => c.connect(device),
                  ), child: const Text('Connect'))),
            if (!c.scanning && c.nearby.isEmpty) const Text('Enable Ecosystem on the other device, then search Nearby.'),
          ],
          if (c.sharedText != null) ListTile(title: Text(c.sharedText!, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: const Text('Shared from Android'), trailing: FilledButton.tonal(
              onPressed: c.connected ? () => c.sendText(c.sharedText!) : null, child: const Text('Send'))),
        ]),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          _textList(context, EcosystemKind.text),
          _screenshots(context),
          _textList(context, EcosystemKind.link),
        ],
      ),
    ]);
  });
}

class _DeviceGraphic extends StatelessWidget {
  const _DeviceGraphic({required this.connected});
  final bool connected;
  @override
  Widget build(BuildContext context) => SizedBox(height: 124, child: CustomPaint(
    painter: _DevicePainter(Theme.of(context).colorScheme, connected),
    size: const Size(double.infinity, 124),
  ));
}

class _DevicePainter extends CustomPainter {
  const _DevicePainter(this.colors, this.connected);
  final ColorScheme colors;
  final bool connected;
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
      canvas.drawPath(Path()..moveTo(136, 48)..lineTo(141, 53)..lineTo(150, 43), tick);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _DevicePainter oldDelegate) => oldDelegate.connected != connected || oldDelegate.colors != colors;
}
