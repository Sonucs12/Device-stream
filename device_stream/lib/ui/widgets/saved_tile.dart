import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../services/download_library.dart';
import 'file_icon.dart';
import 'file_name_text.dart';

/// One downloaded file. Tapping opens it; the menu has the other actions.
class SavedTile extends StatefulWidget {
  const SavedTile({
    super.key,
    required this.saved,
    required this.onOpen,
    required this.onDelete,
    this.onShare,
    this.onCopyImage,
    this.onShowInFolder,
  });

  final SavedFile saved;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback? onShare;
  final VoidCallback? onCopyImage;
  final VoidCallback? onShowInFolder;

  @override
  State<SavedTile> createState() => _SavedTileState();
}

class _SavedTileState extends State<SavedTile> {
  final _menu = MenuController();
  ScrollPosition? _scrollPosition;

  // Observe only the open menu's enclosing scrollable. Native MenuAnchor
  // already handles outside taps and selection.
  void _watchScroll() {
    _stopWatchingScroll();
    _scrollPosition = Scrollable.maybeOf(context)?.position;
    _scrollPosition?.addListener(_closeOnScroll);
  }

  void _closeOnScroll() {
    if (_menu.isOpen) _menu.close();
  }

  void _stopWatchingScroll() {
    _scrollPosition?.removeListener(_closeOnScroll);
    _scrollPosition = null;
  }

  @override
  void dispose() {
    _stopWatchingScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    final onOpen = widget.onOpen;
    final onDelete = widget.onDelete;
    final onShare = widget.onShare;
    final onShowInFolder = widget.onShowInFolder;
    final icon = Icon(fileIcon(saved.name), size: 28);
    final actions = [
      ('Open', onOpen),
      if (widget.onCopyImage != null) ('Copy image', widget.onCopyImage!),
      if (onShare != null) ('Share', onShare!),
      if (onShowInFolder != null) ('Locate file', onShowInFolder!),
      ('Delete', onDelete),
    ];
    return ListTile(
      mouseCursor: SystemMouseCursors.click,
      contentPadding: const EdgeInsets.only(left: 8, right: 4),
      horizontalTitleGap: 8,
      minLeadingWidth: 32,
      minTileHeight: 56,
      minVerticalPadding: 4,
      leading: SizedBox.square(
        dimension: mediaKindFor(saved.name) == MediaKind.image ? 48 : 32,
        child: mediaKindFor(saved.name) == MediaKind.image
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                // Decoded small and cached by Flutter.
                child: Image.file(
                  saved.file,
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  errorBuilder: (_, _, _) => icon,
                ),
              )
            : icon,
      ),
      title: FileNameText(saved.name),
      subtitle: Text(formatBytes(saved.size)),
      trailing: MenuAnchor(
        controller: _menu,
        onOpen: _watchScroll,
        onClose: _stopWatchingScroll,
        style: MenuStyle(
          alignment: AlignmentDirectional.bottomEnd,
          minimumSize: const WidgetStatePropertyAll(Size(112, 0)),
          maximumSize: const WidgetStatePropertyAll(Size(160, double.infinity)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        menuChildren: [
          for (final (label, action) in actions)
            MenuItemButton(
              style: const ButtonStyle(
                alignment: AlignmentDirectional.centerStart,
                padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
                minimumSize: WidgetStatePropertyAll(Size(0, 44)),
              ),
              onPressed: action,
              child: Text(label, textAlign: TextAlign.start),
            ),
        ],
        builder: (context, controller, child) => IconButton(
          tooltip: 'File actions',
          padding: EdgeInsets.zero,
          iconSize: 22,
          icon: const Icon(Icons.more_vert),
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
        ),
      ),
      onTap: onOpen,
    );
  }
}
