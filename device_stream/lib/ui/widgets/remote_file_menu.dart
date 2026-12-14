import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import 'file_icon.dart';

enum _FileAction { open, select }

/// Keep the native opening permission checks in the existing download pipeline.
/// Windows uses a cursor-anchored menu; touch devices use a modal sheet.
Future<void> showRemoteFileMenu(
  BuildContext context, {
  required RemoteEntry entry,
  required bool allowOpen,
  required Future<void> Function() onOpen,
  VoidCallback? onSelect,
  Offset? position,
}) async {
  final actions = [
    if (allowOpen && !entry.isDirectory && !isRunnable(entry.name))
      _FileAction.open,
    if (onSelect != null) _FileAction.select,
  ];
  if (actions.isEmpty) return;
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final _FileAction? action;
  if (position != null) {
    final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final point = overlay.globalToLocal(position);
    action = await showMenu<_FileAction>(
      context: context,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(point.dx, point.dy, 1, 1), overlay.size,
      ),
      color: colors.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: colors.shadow.withValues(alpha: .24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      constraints: const BoxConstraints(minWidth: 248, maxWidth: 320),
      items: [
        PopupMenuItem<_FileAction>(
          enabled: false,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: _FileHeader(entry: entry),
        ),
        const PopupMenuDivider(height: 10),
        for (final item in actions)
          PopupMenuItem<_FileAction>(
            value: item,
            height: 42,
            mouseCursor: SystemMouseCursors.click,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              spacing: 12,
              children: [
                Icon(item.icon, size: 20, color: colors.primary),
                Expanded(child: Text(item.label, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  } else {
    action = await showModalBottomSheet<_FileAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 480),
      backgroundColor: colors.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: _FileHeader(entry: entry, large: true),
              ),
              for (final item in actions)
                ListTile(
                  mouseCursor: SystemMouseCursors.click,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  leading: Icon(item.icon, color: colors.primary),
                  title: Text(item.label),
                  subtitle: Text(item.description),
                  onTap: () => Navigator.pop(sheetContext, item),
                ),
            ],
          ),
        ),
      ),
    );
  }
  if (!context.mounted) return;
  if (action == _FileAction.open) await onOpen();
  if (action == _FileAction.select) onSelect?.call();
}

extension on _FileAction {
  String get label => switch (this) {
    _FileAction.open => 'Open in default app',
    _FileAction.select => 'Select file',
  };
  String get description => switch (this) {
    _FileAction.open => 'Use an installed player or viewer',
    _FileAction.select => 'Choose files for transfer',
  };
  IconData get icon => switch (this) {
    _FileAction.open => Icons.open_in_new,
    _FileAction.select => Icons.check_box_outlined,
  };
}

class _FileHeader extends StatelessWidget {
  const _FileHeader({required this.entry, this.large = false});
  final RemoteEntry entry;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      spacing: 12,
      children: [
        Container(
          width: large ? 48 : 38,
          height: large ? 48 : 38,
          decoration: BoxDecoration(
            color: colors.secondaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            entry.isDirectory ? Icons.folder_outlined : fileIcon(entry.name),
            size: large ? 26 : 22,
            color: colors.onSecondaryContainer,
          ),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                entry.name,
                maxLines: large ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.onSurface, fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                entry.isDirectory ? 'Folder' : formatBytes(entry.size),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
