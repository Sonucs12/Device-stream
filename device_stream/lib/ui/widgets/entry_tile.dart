import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/remote_entry.dart';
import 'busy_button.dart';
import 'file_icon.dart';

/// One file or folder, as a list row or a grid card.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onDownload,
    this.preview,
    this.grid = false,
  });

  final RemoteEntry entry;
  final VoidCallback onOpen;
  final Future<void> Function() onDownload;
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

  Widget get _download => BusyIconButton(
        onPressed: onDownload,
        icon: Icons.download,
        tooltip: 'Download',
      );

  @override
  Widget build(BuildContext context) {
    if (!grid) {
      return ListTile(
        mouseCursor: SystemMouseCursors.click,
        leading: SizedBox.square(dimension: 48, child: _preview(28)),
        title: Text(entry.name),
        subtitle: entry.isDirectory ? null : Text(formatBytes(entry.size)),
        trailing: entry.isDirectory
            ? const Icon(Icons.chevron_right)
            : _download,
        onTap: onOpen,
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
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
                if (!entry.isDirectory) _download,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
