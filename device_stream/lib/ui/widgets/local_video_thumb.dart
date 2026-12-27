import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/local_video.dart';
import '../../services/local_video_library.dart';
import '../../services/local_watch_history.dart';

/// The picture of a video with its length and how much was watched.
class LocalVideoThumb extends StatelessWidget {
  const LocalVideoThumb({super.key, required this.video, this.radius = 8});

  final LocalVideo video;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.movie_outlined,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            FutureBuilder<File?>(
              future: LocalVideoLibrary.instance.picture(video),
              builder: (_, snapshot) {
                final file = snapshot.data;
                if (file == null) return const SizedBox.shrink();
                return Image.file(
                  file,
                  fit: BoxFit.cover,
                  cacheWidth: 360,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                );
              },
            ),
            if (video.duration > Duration.zero)
            Positioned(
              right: 6,
              bottom: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 3,
                    children: [
                      const Icon(Icons.play_arrow, size: 12, color: Colors.white),
                      Text(
                        formatDuration(video.duration),
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ListenableBuilder(
                listenable: LocalWatchHistory.instance,
                builder: (_, _) {
                  final entry = LocalWatchHistory.instance.entry(video.path);
                  if (entry == null) return const SizedBox.shrink();
                  return LinearProgressIndicator(
                    value: entry.progress,
                    minHeight: 3,
                    backgroundColor: Colors.white24,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
