import 'dart:io';

import 'package:flutter/material.dart';

import '../../controllers/ecosystem_controller.dart';
import 'file_name_text.dart';
import 'options_sheet.dart';

typedef ImageTask = Future<void> Function(EcosystemItem item);

enum _ImageAction { view, copy, save }

/// Only the pictures. Windows shows the actions on hover; on a phone a tap
/// opens a sheet with them.
class ScreenshotGrid extends StatelessWidget {
  const ScreenshotGrid({
    super.key,
    required this.items,
    required this.onSave,
    this.onCopy,
  });

  final List<EcosystemItem> items;
  final ImageTask onSave;

  /// Null where the image cannot be put on the clipboard.
  final ImageTask? onCopy;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 640 ? 3 : width >= 300 ? 2 : 1;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: 200,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) => _ScreenshotTile(
              key: ValueKey(items[index].id),
              item: items[index],
              onSave: onSave,
              onCopy: onCopy,
            ),
          );
        },
      );
}

class _ScreenshotTile extends StatefulWidget {
  const _ScreenshotTile({
    super.key,
    required this.item,
    required this.onSave,
    required this.onCopy,
  });

  final EcosystemItem item;
  final ImageTask onSave;
  final ImageTask? onCopy;

  @override
  State<_ScreenshotTile> createState() => _ScreenshotTileState();
}

class _ScreenshotTileState extends State<_ScreenshotTile> {
  /// Only the buttons listen, so hovering does not redraw the picture.
  final _hover = ValueNotifier(false);

  bool get _hasMouse => Platform.isWindows;

  void _view() => showImagePreview(
        context,
        widget.item,
        onSave: widget.onSave,
        onCopy: widget.onCopy,
      );

  Future<void> _menu() async {
    final action = await showOptions<_ImageAction>(
      context,
      title: 'Screenshot',
      options: [
        const Option(_ImageAction.view, 'View', icon: Icons.open_in_full),
        if (widget.onCopy != null)
          const Option(_ImageAction.copy, 'Copy image', icon: Icons.copy),
        const Option(_ImageAction.save, 'Save', icon: Icons.download),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _ImageAction.view:
        _view();
      case _ImageAction.copy:
        await widget.onCopy?.call(widget.item);
      case _ImageAction.save:
        await widget.onSave(widget.item);
    }
  }

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.item.file;
    final picture = file == null
        ? const Icon(Icons.broken_image)
        : Image.file(
            file,
            fit: BoxFit.contain,
            cacheWidth: 360,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
          );
    return MouseRegion(
      onEnter: _hasMouse ? (_) => _hover.value = true : null,
      onExit: _hasMouse ? (_) => _hover.value = false : null,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _hasMouse ? _view : _menu,
          child: Stack(
            fit: StackFit.expand,
            children: [
              picture,
              if (_hasMouse)
                Positioned(
                  top: 6,
                  right: 6,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _hover,
                    builder: (context, hovering, child) => IgnorePointer(
                      ignoring: !hovering,
                      child: AnimatedOpacity(
                        opacity: hovering ? 1 : 0,
                        duration: const Duration(milliseconds: 120),
                        child: child,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        if (widget.onCopy != null)
                          _HoverButton(
                            icon: Icons.copy,
                            tooltip: 'Copy image',
                            onPressed: () => widget.onCopy!(widget.item),
                          ),
                        _HoverButton(
                          icon: Icons.open_in_full,
                          tooltip: 'View',
                          onPressed: _view,
                        ),
                        _HoverButton(
                          icon: Icons.download,
                          tooltip: 'Save',
                          onPressed: () => widget.onSave(widget.item),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverButton extends StatelessWidget {
  const _HoverButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        visualDensity: VisualDensity.compact,
      );
}

/// The large view of one image, with the same actions.
Future<void> showImagePreview(
  BuildContext context,
  EcosystemItem item, {
  required ImageTask onSave,
  ImageTask? onCopy,
}) => showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800, maxHeight: 650),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(child: FileNameText(item.value)),
                    if (onCopy != null)
                      IconButton(
                        onPressed: () => onCopy(item),
                        icon: const Icon(Icons.copy),
                        tooltip: 'Copy image',
                      ),
                    IconButton(
                      onPressed: () => onSave(item),
                      icon: const Icon(Icons.download),
                      tooltip: 'Save',
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  child: Image.file(
                    item.file!,
                    errorBuilder: (_, _, _) => const Text('Image unavailable'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
