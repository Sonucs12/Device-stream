import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/local_video.dart';
import '../../services/local_video_library.dart';
import '../../services/local_watch_history.dart';
import 'dialogs.dart';
import 'messages.dart';
import 'options_sheet.dart';

enum _Action { share, delete }

/// The picture of a video with its length and how much was watched.
class LocalVideoThumb extends StatelessWidget {
  const LocalVideoThumb({super.key, required this.video, this.radius = 8});

  final LocalVideo video;
  final double radius;

  Future<void> _actions(BuildContext context) async {
    final action = await showOptions<_Action>(
      context,
      title: video.name,
      options: [
        const Option(_Action.share, 'Share', icon: Icons.share_outlined),
        Option(_Action.delete, 'Delete', icon: Icons.delete_outline,
            iconColor: Theme.of(context).colorScheme.error),
      ],
    );
    if (!context.mounted || action == null) return;
    final deleting = action == _Action.delete;
    if (deleting && !await confirmDialog(context,
        title: 'Delete video?', detail: video.name,
        message: 'Permanently delete this video from this phone?',
        action: 'Delete')) return;
    try {
      final library = LocalVideoLibrary.instance;
      if (deleting) {
        await library.deleteVideo(video);
      } else {
        await library.shareVideo(video);
      }
    } catch (_) {
      if (context.mounted) {
        showMessage(context, deleting ? 'Could not delete this video.' :
            'Could not share this video.', error: true);
      }
    }
  }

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
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: 'Video options',
                onPressed: () => _actions(context),
                icon: const CircleAvatar(
                  radius: 15,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.more_vert, size: 20, color: Colors.white),
                ),
              ),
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
