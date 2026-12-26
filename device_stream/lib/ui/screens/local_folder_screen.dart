import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/local_video.dart';
import '../../models/remote_entry.dart';
import '../../services/local_video_library.dart';
import '../navigation.dart';
import '../widgets/local_video_thumb.dart';
import 'player_screen.dart';

/// Plays videos stored on this phone with the same player as shared files.
Future<void> playLocalVideos(
  BuildContext context,
  List<LocalVideo> videos,
  int index,
) =>
    pushPage<void>(
      context,
      PlayerScreen(
        playlist: [
          for (final video in videos)
            RemoteEntry(
              name: video.name,
              path: video.path,
              isDirectory: false,
              size: video.size,
              modified: video.modified,
            ),
        ],
        subtitleFiles: const [],
        initialIndex: index,
      ),
    );

/// The videos of one folder.
class LocalFolderScreen extends StatelessWidget {
  const LocalFolderScreen({super.key, required this.folder});

  final LocalFolder folder;

  @override
  Widget build(BuildContext context) {
    final library = LocalVideoLibrary.instance;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final current = library.folders.where((f) => f.path == folder.path).firstOrNull;
        return _contents(context, current?.videos ?? const []);
      },
    );
  }

  Widget _contents(BuildContext context, List<LocalVideo> videos) {
    return Scaffold(
      appBar: AppBar(title: Text(folder.name)),
      body: videos.isEmpty ? const Center(child: Text('No videos in this folder.')) : ListView.builder(
        itemCount: videos.length,
        itemBuilder: (context, i) {
          final video = videos[i];
          return InkWell(
            onTap: () => playLocalVideos(context, videos, i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                spacing: 12,
                children: [
                  SizedBox(width: 132, child: LocalVideoThumb(video: video)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          video.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        Text(
                          video.duration > Duration.zero
                              ? '${formatDuration(video.duration)} · ${formatBytes(video.size)}'
                              : formatBytes(video.size),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
