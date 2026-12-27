import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/local_video.dart';
import '../../models/remote_entry.dart';
import '../../services/local_video_library.dart';
import '../navigation.dart';
import '../widgets/local_video_actions.dart';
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
class LocalFolderScreen extends StatefulWidget {
  const LocalFolderScreen({super.key, required this.folder});

  final LocalFolder folder;

  @override
  State<LocalFolderScreen> createState() => _LocalFolderScreenState();
}

class _LocalFolderScreenState extends State<LocalFolderScreen> {
  final _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  void _toggle(LocalVideo video) => setState(() {
    if (!_selected.add(video.path)) _selected.remove(video.path);
  });

  @override
  Widget build(BuildContext context) {
    final library = LocalVideoLibrary.instance;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final current = library.folders.where((f) => f.path == widget.folder.path).firstOrNull;
        final videos = current?.videos ?? const <LocalVideo>[];
        // Videos deleted elsewhere leave the selection.
        _selected.retainAll({for (final v in videos) v.path});
        return _contents(context, videos);
      },
    );
  }

  Widget _contents(BuildContext context, List<LocalVideo> videos) {
    final theme = Theme.of(context);
    final chosen = [for (final v in videos) if (_selected.contains(v.path)) v];
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _selecting
              ? IconButton(
                  tooltip: 'Cancel selection',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_selected.clear),
                )
              : null,
          title: Text(_selecting ? '${_selected.length} selected' : widget.folder.name),
          actions: [
            if (_selecting)
              IconButton(
                tooltip: 'Select all',
                icon: const Icon(Icons.select_all),
                onPressed: () => setState(() =>
                    _selected.addAll([for (final v in videos) v.path])),
              ),
          ],
        ),
        body: videos.isEmpty ? const Center(child: Text('No videos in this folder.')) : ListView.builder(
          itemCount: videos.length,
          itemBuilder: (context, i) {
            final video = videos[i];
            final picked = _selected.contains(video.path);
            return InkWell(
              onTap: _selecting ? () => _toggle(video) : () => playLocalVideos(context, videos, i),
              onLongPress: () => _toggle(video),
              child: Padding(
                padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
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
                            style: theme.textTheme.bodyMedium,
                          ),
                          Text(
                            video.duration > Duration.zero
                                ? '${formatDuration(video.duration)} · ${formatBytes(video.size)}'
                                : formatBytes(video.size),
                            style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    // Same slot for the menu and the check circle, so the row never shifts.
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: _selecting
                          ? Center(child: _CheckCircle(checked: picked))
                          : IconButton(
                              tooltip: 'Video options',
                              icon: const Icon(Icons.more_vert),
                              onPressed: () => showLocalVideoActions(context, video),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        bottomNavigationBar: _selecting
            ? SafeArea(
                child: Material(
                  color: theme.colorScheme.surfaceContainer,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          icon: const Icon(Icons.share_outlined),
                          label: const Text('Share'),
                          onPressed: () async {
                            if (await shareLocalVideos(context, chosen)) {
                              if (mounted) setState(_selected.clear);
                            }
                          },
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Delete'),
                          onPressed: () async {
                            if (await deleteLocalVideos(context, chosen)) {
                              if (mounted) setState(_selected.clear);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? colors.primary : Colors.transparent,
        border: Border.all(color: checked ? colors.primary : colors.outline, width: 2),
      ),
      child: checked ? Icon(Icons.check, size: 16, color: colors.onPrimary) : null,
    );
  }
}
