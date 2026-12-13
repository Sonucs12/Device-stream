import 'package:flutter/material.dart';

import '../../core/media_types.dart';

IconData fileIcon(String name) => switch (mediaKindFor(name)) {
      MediaKind.video => Icons.movie,
      MediaKind.audio => Icons.music_note,
      MediaKind.image => Icons.image,
      MediaKind.other => mimeTypeFor(name) == 'application/pdf'
          ? Icons.picture_as_pdf
          : Icons.insert_drive_file,
    };
