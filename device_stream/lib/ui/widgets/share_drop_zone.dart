import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

/// Windows file/folder drop target. Uses the same callbacks as the pickers.
class ShareDropZone extends StatefulWidget {
  const ShareDropZone({super.key, required this.enabled, required this.onDrop,
    required this.onFiles, required this.onFolder});
  final bool enabled;
  final Future<void> Function(List<String>) onDrop;
  final Future<void> Function() onFiles;
  final Future<void> Function() onFolder;

  @override
  State<ShareDropZone> createState() => _ShareDropZoneState();
}

class _ShareDropZoneState extends State<ShareDropZone> {
  bool _dragging = false;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return DropTarget(
      onDragEntered: (_) { if (widget.enabled) setState(() => _dragging = true); },
      onDragExited: (_) { if (mounted) setState(() => _dragging = false); },
      onDragDone: (details) {
        setState(() => _dragging = false);
        if (!widget.enabled) return;
        final paths = details.files.map((file) => file.path).where((p) => p.isNotEmpty).toSet().toList();
        if (paths.isNotEmpty) unawaited(widget.onDrop(paths));
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        decoration: BoxDecoration(
          color: Color.alphaBlend(c.primary.withValues(alpha: _dragging ? .22 : .08), c.surfaceContainer),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _dragging ? c.primary : Colors.transparent, width: 1.5),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
          SizedBox(width: 144, height: 94, child: CustomPaint(painter: _DropArt(c))),
          Text(_dragging ? 'Release to share' : 'Drop files or folders here',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          MenuAnchor(
            menuChildren: [
              MenuItemButton(leadingIcon: const Icon(Icons.insert_drive_file_outlined),
                onPressed: widget.enabled ? () => unawaited(widget.onFiles()) : null,
                child: const Text('Select files')),
              MenuItemButton(leadingIcon: const Icon(Icons.folder_outlined),
                onPressed: widget.enabled ? () => unawaited(widget.onFolder()) : null,
                child: const Text('Select folder')),
            ],
            builder: (context, controller, child) => FilledButton.tonal(
              onPressed: widget.enabled ? () {
                if (controller.isOpen) { controller.close(); } else { controller.open(); }
              } : null,
              child: const Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                Icon(Icons.add, size: 18), Text('Select'), Icon(Icons.expand_more, size: 18),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _DropArt extends CustomPainter {
  const _DropArt(this.colors);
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
  bool shouldRepaint(covariant _DropArt oldDelegate) => oldDelegate.colors != colors;
}
