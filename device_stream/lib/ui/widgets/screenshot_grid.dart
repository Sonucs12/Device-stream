import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../controllers/ecosystem_controller.dart';
import 'file_name_text.dart';
import 'heading_style.dart';
import '../../core/formatters.dart';
import 'item_action_menu.dart';

typedef ImageTask = Future<void> Function(EcosystemItem item);

enum _ImageAction { view, open, copy, save, remove }

bool get _mobile => defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Decode a bounded thumbnail in memory, preserving the original aspect ratio.
/// The original file is unchanged and used directly by the full image viewer.
ImageProvider _thumbnail(File file, int pixels) => ResizeImage(
  FileImage(file), width: pixels, height: pixels, policy: ResizeImagePolicy.fit,
);

/// Shared screenshot actions, presented as a cursor menu or a touch sheet.
Future<void> showScreenshotMenu(BuildContext context, EcosystemItem item, {
  required VoidCallback onView,
  required ImageTask onSave,
  ImageTask? onCopy,
  ImageTask? onOpen,
  ImageTask? onRemove,
  Offset? position,
}) async {
  final action = await showItemActionMenu<_ImageAction>(context,
    title: item.value,
    subtitle: 'Image · ${formatBytes(item.size)}',
    icon: Icons.image_outlined,
    leading: item.file == null ? null : Image(
      image: _thumbnail(item.file!, 144),
      key: const ValueKey('screenshot-menu-thumbnail'),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
    ),
    position: position,
    actions: [
      const ItemMenuAction(_ImageAction.view, 'View', Icons.open_in_full),
      if (onOpen != null)
        ItemMenuAction(_ImageAction.open, position == null ? 'Open in gallery' : 'Open in default app',
          Icons.open_in_new),
      if (onCopy != null)
        const ItemMenuAction(_ImageAction.copy, 'Copy image', Icons.copy),
      const ItemMenuAction(_ImageAction.save, 'Save', Icons.download),
      if (item.sent && onRemove != null)
        const ItemMenuAction(_ImageAction.remove, 'Remove screenshot', Icons.close),
    ],
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case _ImageAction.view: onView();
    case _ImageAction.open: await onOpen?.call(item);
    case _ImageAction.copy: await onCopy?.call(item);
    case _ImageAction.save: await onSave(item);
    case _ImageAction.remove: await onRemove?.call(item);
  }
}

/// Only the pictures. Windows shows the actions on hover; on a phone a tap
/// opens a sheet with them.
class ScreenshotGrid extends StatelessWidget {
  const ScreenshotGrid({
    super.key,
    required this.items,
    required this.onSave,
    this.onCopy,
    this.onOpen,
    this.onRemove,
  });

  final List<EcosystemItem> items;
  final ImageTask onSave;

  /// Null where the image cannot be put on the clipboard.
  final ImageTask? onCopy;
  final ImageTask? onOpen;
  final ImageTask? onRemove;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = _mobile ? 2 : width >= 640 ? 4 : width >= 300 ? 2 : 1;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: _mobile ? null : 200,
              childAspectRatio: 1,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) => _ScreenshotTile(
              key: ValueKey(items[index].id),
              item: items[index],
              onSave: onSave,
              onCopy: onCopy,
              onOpen: onOpen,
              onRemove: items[index].sent ? onRemove : null,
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
    required this.onOpen,
    required this.onRemove,
  });

  final EcosystemItem item;
  final ImageTask onSave;
  final ImageTask? onCopy;
  final ImageTask? onOpen;
  final ImageTask? onRemove;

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

  Future<void> _menu([Offset? position]) => showScreenshotMenu(
    context, widget.item,
    onView: _view,
    onSave: widget.onSave,
    onCopy: widget.onCopy,
    onOpen: widget.onOpen,
    onRemove: widget.onRemove,
    position: position,
  );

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
        : Image(
            image: _thumbnail(file, 360),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
          );
    return MouseRegion(
      onEnter: _hasMouse ? (_) => _hover.value = true : null,
      onExit: _hasMouse ? (_) => _hover.value = false : null,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide.none,
        ),
        borderOnForeground: true,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _hasMouse ? _view : () => _menu(),
          onSecondaryTapUp: _hasMouse ? (details) => _menu(details.globalPosition) : null,
          onLongPress: _hasMouse ? null : () => _menu(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              picture,
              if (_hasMouse)
                Positioned(
                  top: 6,
                  right: 6,
                  left: 6,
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
                    child: _ImageActions(
                      onCopy: widget.onCopy == null ? null : () => widget.onCopy!(widget.item),
                      onView: _view,
                      onSave: () => widget.onSave(widget.item),
                      onRemove: widget.onRemove == null ? null : () => widget.onRemove!(widget.item),
                      wrap: true,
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

/// Shared action styling in thumbnails and full-image previews.
class _ImageActions extends StatelessWidget {
  const _ImageActions({this.onCopy, this.onView, required this.onSave, this.onClose, this.onRemove, this.wrap = false});
  final VoidCallback? onCopy;
  final VoidCallback? onView;
  final VoidCallback onSave;
  final VoidCallback? onClose;
  final VoidCallback? onRemove;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      if (onCopy != null) _HoverButton(icon: Icons.copy, tooltip: 'Copy image', onPressed: onCopy!),
      if (onView != null) _HoverButton(icon: Icons.open_in_full, tooltip: 'View', onPressed: onView!),
      _HoverButton(icon: Icons.download, tooltip: 'Save', onPressed: onSave),
      if (onRemove != null) _HoverButton(icon: Icons.close, tooltip: 'Remove screenshot', onPressed: onRemove!),
      if (onClose != null) _HoverButton(icon: Icons.close, tooltip: 'Close', onPressed: onClose!),
    ];
    return wrap ? Wrap(alignment: WrapAlignment.end, spacing: 4, runSpacing: 4, children: buttons)
        : Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: buttons);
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
      builder: (context) {
        final toolbar = Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(child: FileNameText(item.value, style: appHeadingStyle(context))),
              _ImageActions(
                onCopy: onCopy == null ? null : () => onCopy(item),
                onSave: () => onSave(item),
                onClose: () => Navigator.pop(context),
              ),
            ],
          ),
        );
        // Decode the original cached file, not the resized grid thumbnail.
        final picture = InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(
            child: item.file == null
                ? const Text('Image unavailable')
                : Image.file(
                    item.file!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Text('Image unavailable'),
                  ),
          ),
        );
        if (_mobile) {
          return Dialog.fullscreen(
            child: SafeArea(
              child: Column(
                children: [
                  toolbar,
                  Expanded(child: picture),
                ],
              ),
            ),
          );
        }
        return Dialog(
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 800),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800, maxHeight: 650),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                toolbar,
                Flexible(child: picture),
              ],
            ),
          ),
        );
      },
    );
