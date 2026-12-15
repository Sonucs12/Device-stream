import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../services/download_library.dart';
import 'file_icon.dart';

/// One downloaded file. Tapping opens it; the menu has the other actions.
class SavedTile extends StatelessWidget {
  const SavedTile({
    super.key,
    required this.saved,
    required this.onOpen,
    required this.onDelete,
    this.onShare,
    this.onShowInFolder,
  });

  final SavedFile saved;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback? onShare;
  final VoidCallback? onShowInFolder;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(fileIcon(saved.name), size: 28);
    final actions = [
      ('Open', onOpen),
      if (onShare != null) ('Share', onShare!),
      if (onShowInFolder != null) ('Locate file', onShowInFolder!),
      ('Delete', onDelete),
    ];
    return ListTile(
      mouseCursor: SystemMouseCursors.click,
      contentPadding: const EdgeInsets.only(left: 8, right: 4),
      horizontalTitleGap: 12,
      leading: SizedBox.square(
        dimension: 48,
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
      title: Text(saved.name),
      subtitle: Text(formatBytes(saved.size)),
      trailing: PopupMenuButton<VoidCallback>(
        tooltip: 'File actions',
        padding: EdgeInsets.zero,
        iconSize: 22,
        constraints: const BoxConstraints(minWidth: 112, maxWidth: 160),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          for (final (label, action) in actions)
            PopupMenuItem(
              value: action,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(child: Text(label, textAlign: TextAlign.center)),
            ),
        ],
      ),
      onTap: onOpen,
    );
  }
}
