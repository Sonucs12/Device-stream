import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import 'file_icon.dart';
import 'item_action_menu.dart';

enum _FileAction { open, select }

/// Keep the existing remote-file permission checks; share menu presentation.
Future<void> showRemoteFileMenu(
  BuildContext context, {
  required RemoteEntry entry,
  required bool allowOpen,
  required Future<void> Function() onOpen,
  VoidCallback? onSelect,
  Offset? position,
}) async {
  final action = await showItemActionMenu<_FileAction>(
    context,
    title: entry.name,
    subtitle: entry.isDirectory ? 'Folder' : formatBytes(entry.size),
    icon: entry.isDirectory ? Icons.folder_outlined : fileIcon(entry.name),
    position: position,
    actions: [
      if (allowOpen && !entry.isDirectory && !isRunnable(entry.name))
        const ItemMenuAction(_FileAction.open, 'Open in default app', Icons.open_in_new,
          description: 'Use an installed player or viewer'),
      if (onSelect != null)
        const ItemMenuAction(_FileAction.select, 'Select file', Icons.check_box_outlined,
          description: 'Choose files for transfer'),
    ],
  );
  if (!context.mounted) return;
  if (action == _FileAction.open) await onOpen();
  if (action == _FileAction.select) onSelect?.call();
}
