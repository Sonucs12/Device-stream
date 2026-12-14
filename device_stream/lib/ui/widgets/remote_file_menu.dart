import 'package:flutter/material.dart';

import '../../core/media_types.dart';
import '../../models/remote_entry.dart';
import 'options_sheet.dart';

/// Native opening always goes through the permission-checked download pipeline.
Future<void> showRemoteFileMenu(
  BuildContext context, {
  required RemoteEntry entry,
  required bool allowOpen,
  required Future<void> Function() onOpen,
  VoidCallback? onSelect,
  Offset? position,
}) async {
  final options = [
    if (allowOpen && !entry.isDirectory && !isRunnable(entry.name))
      const Option('open', 'Open in default app', icon: Icons.open_in_new),
    if (onSelect != null)
      const Option('select', 'Select file', icon: Icons.check_box_outlined),
  ];
  if (options.isEmpty) return;
  final String? action;
  if (position != null) {
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final point = overlay.globalToLocal(position);
    action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromSize(Rect.fromLTWH(point.dx, point.dy, 1, 1), overlay.size),
      items: [
        for (final option in options)
          PopupMenuItem(value: option.value, child: Row(spacing: 8, children: [
            Icon(option.icon), Text(option.label),
          ])),
      ],
    );
  } else {
    action = await showOptions<String>(context, title: entry.name, options: options);
  }
  if (!context.mounted) return;
  if (action == 'open') await onOpen();
  if (action == 'select') onSelect?.call();
}
