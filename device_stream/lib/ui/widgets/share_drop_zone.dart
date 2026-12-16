import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import 'options_sheet.dart';

enum _Pick { files, folder, all }

/// The place to start sharing. Windows accepts dropped files and folders; on
/// a phone, tapping it opens a sheet with the same choices.
class ShareDropZone extends StatefulWidget {
  const ShareDropZone({
    super.key,
    required this.enabled,
    required this.onFiles,
    this.onFolder,
    this.onDrop,
    this.onAll,
    this.externalDrop = false,
    this.externalDragging = false,
  });

  final bool enabled;
  final bool externalDrop;
  final bool externalDragging;
  final Future<void> Function() onFiles;
  final Future<void> Function()? onFolder;
  bool get filesOnly => onFolder == null;

  /// Windows only.
  final Future<void> Function(List<String>)? onDrop;

  /// Phone only: share the whole storage.
  final Future<void> Function()? onAll;

  @override
  State<ShareDropZone> createState() => _ShareDropZoneState();
}

class _ShareDropZoneState extends State<ShareDropZone> {
  bool _dragging = false;

  bool get _canDrop => Platform.isWindows && (widget.onDrop != null || widget.externalDrop);
  bool get _dragActive => _dragging || widget.externalDragging;

  Future<void> _choose() async {
    if (widget.filesOnly) {
      await widget.onFiles();
      return;
    }
    final pick = await showOptions<_Pick>(
      context,
      title: 'Choose what to share',
      headingIcon: Icons.folder_open,
      options: [
        const Option(_Pick.files, 'Select files', icon: Icons.insert_drive_file, iconColor: Colors.blue),
        const Option(_Pick.folder, 'Select folder', icon: Icons.folder, iconColor: Colors.amber),
        if (widget.onAll != null)
          const Option(_Pick.all, 'Share all phone files', icon: Icons.phone_android, iconColor: Colors.teal),
      ],
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case _Pick.files:
        await widget.onFiles();
      case _Pick.folder:
        await widget.onFolder?.call();
      case _Pick.all:
        await widget.onAll?.call();
    }
  }

  Widget _selectButton() {
    if (!_canDrop) {
      // The same button opens the sheet, so the whole card is one target.
      return FilledButton.tonal(
        onPressed: widget.enabled ? _choose : null,
        child: const Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
          Icon(Icons.add, size: 18), Text('Select'),
        ]),
      );
    }
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.insert_drive_file, color: Colors.blue),
          onPressed: widget.enabled ? () => unawaited(widget.onFiles()) : null,
          child: const Text('Select files'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.folder, color: Colors.amber),
          onPressed: widget.enabled ? () => unawaited(widget.onFolder!()) : null,
          child: const Text('Select folder'),
        ),
      ],
      builder: (context, controller, child) => FilledButton.tonal(
        onPressed: widget.enabled
            ? () => controller.isOpen ? controller.close() : controller.open()
            : null,
        child: const Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
          Icon(Icons.add, size: 18), Text('Select'), Icon(Icons.expand_more, size: 18),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: Color.alphaBlend(c.primary.withValues(alpha: _dragActive ? .22 : .08), c.surfaceContainer),
        borderRadius: BorderRadius.circular(16),
        border: _canDrop ? null : Border.all(color: Colors.transparent, width: 1.5),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
        SizedBox(width: 144, height: 94, child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 120),
          // AnimatedSwitcher lays out its children loosely. Give the vector
          // artwork an explicit size so it cannot collapse to zero.
          child: _dragActive && _canDrop
              ? Center(key: const ValueKey('drop-pointer'),
                  child: Icon(Icons.file_download_outlined, size: 58, color: c.primary))
              : CustomPaint(
                  key: const ValueKey('drop-art'),
                  size: const Size(144, 94),
                  painter: DropArt(c),
                ),
        )),
        Text(
          _dragActive
              ? (widget.filesOnly ? 'Release to select' : 'Release to share')
              : widget.filesOnly
                  ? (_canDrop ? 'Drop files here' : 'Tap to select files')
                  : (_canDrop ? 'Drop files or folders here' : 'Tap to select files or folders'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (!widget.filesOnly) _selectButton(),
      ]),
    );
    if (!_canDrop) {
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.enabled ? _choose : null,
        child: box,
      );
    }
    if (widget.externalDrop) {
      return CustomPaint(
        foregroundPainter: DashedDropBorder(_dragActive ? c.primary : c.outline),
        child: InkWell(borderRadius: BorderRadius.circular(16),
          onTap: widget.enabled ? _choose : null, child: box),
      );
    }
    return DropTarget(
      onDragEntered: (_) { if (widget.enabled) setState(() => _dragging = true); },
      onDragExited: (_) { if (mounted) setState(() => _dragging = false); },
      onDragDone: (details) {
        setState(() => _dragging = false);
        if (!widget.enabled) return;
        final paths = details.files.map((file) => file.path).where((p) => p.isNotEmpty).toSet().toList();
        if (paths.isNotEmpty) unawaited(widget.onDrop!(paths));
      },
      child: CustomPaint(
        foregroundPainter: DashedDropBorder(_dragActive ? c.primary : c.outline),
        child: widget.filesOnly ? InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: widget.enabled ? _choose : null,
          child: box,
        ) : box,
      ),
    );
  }
}

class DashedDropBorder extends CustomPainter {
  const DashedDropBorder(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1), const Radius.circular(15)));
    final paint = Paint()..color = color..style = PaintingStyle.stroke
      ..strokeWidth = 1.5..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      for (double start = 0; start < metric.length; start += 12) {
        canvas.drawPath(metric.extractPath(start, (start + 7).clamp(0.0, metric.length).toDouble()), paint);
      }
    }
  }
  @override
  bool shouldRepaint(covariant DashedDropBorder oldDelegate) => oldDelegate.color != color;
}

class DropArt extends CustomPainter {
  const DropArt(this.colors);
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 144, size.height / 94);
    final edge = Paint()..color = colors.primary..style = PaintingStyle.stroke..strokeWidth = 1.5;
    final fill = Paint()..color = colors.secondaryContainer;
    canvas.save();
    canvas.translate(42, 45);
    canvas.rotate(-.20);
    final paper = RRect.fromRectAndRadius(const Rect.fromLTWH(-29, -33, 56, 72), const Radius.circular(6));
    canvas.drawRRect(paper, fill);
    canvas.drawRRect(paper, edge);
    final ink = Paint()..color = colors.onSecondaryContainer.withValues(alpha: .8)..strokeWidth = 2.5..strokeCap = StrokeCap.round;
    for (var y = -14.0; y <= 8; y += 11) {
      canvas.drawLine(Offset(-19, y), Offset(y == 8 ? 6 : 16, y), ink);
    }
    canvas.restore();
    canvas.save();
    canvas.translate(93, 46);
    canvas.rotate(.16);
    final back = Path()..moveTo(-29,-29)..lineTo(-8,-29)..lineTo(1,-20)..lineTo(35,-20)..lineTo(35,33)..lineTo(-29,33)..close();
    canvas.drawPath(back, fill);
    canvas.drawPath(back, edge);
    final front = Path()..moveTo(-27,-10)..lineTo(42,-10)..lineTo(35,33)..lineTo(-29,33)..close();
    canvas.drawPath(front, Paint()..color = colors.primary.withValues(alpha: .82));
    canvas.restore();
    canvas.drawCircle(const Offset(74,74), 19, Paint()..color = colors.secondaryContainer);
    canvas.drawCircle(const Offset(74,74), 19, edge);
    final plus = Paint()..color = colors.primary..strokeWidth = 2.8..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(64,74), const Offset(84,74), plus);
    canvas.drawLine(const Offset(74,64), const Offset(74,84), plus);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant DropArt oldDelegate) => oldDelegate.colors != colors;
}
