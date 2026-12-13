import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/media_types.dart';
import '../../services/download_library.dart';
import 'file_icon.dart';

/// One downloaded file. Tapping opens it.
class SavedTile extends StatelessWidget {
  const SavedTile({super.key, required this.saved, required this.onOpen});

  final SavedFile saved;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(fileIcon(saved.name), size: 28);
    return ListTile(
      mouseCursor: SystemMouseCursors.click,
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
      trailing: const Icon(Icons.open_in_new),
      onTap: onOpen,
    );
  }
}
