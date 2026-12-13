import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../models/remote_entry.dart';

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onDownload,
    this.thumbnail,
  });

  final RemoteEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final ImageProvider? thumbnail;

  IconData get _icon {
    if (entry.isDirectory) return Icons.folder;
    return switch (entry.kind) {
      MediaKind.video => Icons.movie,
      MediaKind.audio => Icons.music_note,
      MediaKind.image => Icons.image,
      MediaKind.other => Icons.insert_drive_file,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: SizedBox.square(
        dimension: 48,
        child: thumbnail == null
            ? Icon(_icon)
            : Image(
                image: thumbnail!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(_icon),
              ),
      ),
      title: Text(entry.name),
      subtitle: entry.isDirectory ? null : Text(formatBytes(entry.size)),
      trailing: entry.isDirectory
          ? const Icon(Icons.chevron_right)
          : IconButton(
              onPressed: onDownload,
              icon: const Icon(Icons.download),
              tooltip: 'Download',
            ),
      onTap: onOpen,
    );
  }
}
