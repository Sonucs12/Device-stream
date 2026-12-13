import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';

/// One file or folder, as a list row or a grid card.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onDownload,
    this.thumbnail,
    this.grid = false,
  });

  final RemoteEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final ImageProvider? thumbnail;
  final bool grid;

  IconData get _icon {
    if (entry.isDirectory) return Icons.folder;
    return switch (entry.kind) {
      MediaKind.video => Icons.movie,
      MediaKind.audio => Icons.music_note,
      MediaKind.image => Icons.image,
      MediaKind.other => Icons.insert_drive_file,
    };
  }

  Widget _preview(double iconSize) => thumbnail == null
      ? Icon(_icon, size: iconSize)
      : Image(
          image: thumbnail!,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(_icon, size: iconSize),
        );

  Widget get _download => IconButton(
        onPressed: onDownload,
        icon: const Icon(Icons.download),
        tooltip: 'Download',
      );

  @override
  Widget build(BuildContext context) {
    if (!grid) {
      return ListTile(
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
