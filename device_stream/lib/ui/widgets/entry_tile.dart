import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/remote_entry.dart';
import 'file_icon.dart';
import 'file_name_text.dart';

/// One file or folder, as a list row or a grid card.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.download,
    this.preview,
    this.grid = false,
    this.onLongPress,
    this.onSecondaryTapDown,
    this.selected = false,
  });

  final RemoteEntry entry;
  final VoidCallback onOpen;
  final VoidCallback? onLongPress;
  final GestureTapDownCallback? onSecondaryTapDown;
  final bool selected;

  /// The button that saves this file.
  final Widget download;
  /// Replaces the file icon, such as with a small picture.
  final Widget Function(Widget icon)? preview;
  final bool grid;

  Widget _preview(double iconSize) {
    final icon = Icon(
      entry.isDirectory ? Icons.folder : fileIcon(entry.name),
      size: iconSize,
    );
    return preview?.call(icon) ?? icon;
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onSecondaryTapDown: onSecondaryTapDown,
    child: _tile(context),
  );

  Widget _tile(BuildContext context) {
    if (!grid) {
      return ListTile(
        mouseCursor: SystemMouseCursors.click,
        leading: SizedBox.square(dimension: 48, child: _preview(28)),
        title: FileNameText(entry.name),
        subtitle: entry.isDirectory ? null : Text(formatBytes(entry.size)),
        trailing: entry.isDirectory
            ? const Icon(Icons.chevron_right)
            : download,
        onTap: onOpen,
        onLongPress: onLongPress,
        selected: selected,
      );
    }
    return Card(
      color: selected ? Theme.of(context).colorScheme.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onLongPress,
        mouseCursor: SystemMouseCursors.click,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _preview(56)),
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      entry.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (!entry.isDirectory) download,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
